"""Lightweight Room-Code Lobby Manager, WebSocket Proxy & GitHub Releases Auto-Updater.

Runs inside a single small-footprint Docker container (<500 MB disk):
- Redirects browser visits (/) to GitHub Releases for the Windows Forward+ download
- Creates 5-char unambiguous Room Codes (POST /api/rooms), spawns per-room headless Godot servers
- Proxies wss://<domain>/ws/<CODE> bidirectionally to each room's localhost WebSocket server
- Reaps idle rooms after ROOM_IDLE_SECONDS (default 180s) and caps concurrency at MAX_ROOMS (default 4)
- Auto-updates BreakLock-Server-*.pck from GitHub Releases (tag `server-latest`) via signed webhook
  (POST /api/admin/update) + 5-min fallback poll with graceful drain
"""
from __future__ import annotations

import asyncio
import hashlib
import hmac
import logging
import os
import re
import secrets
import shutil
import time
from datetime import datetime, timezone
from dataclasses import dataclass, field
from pathlib import Path

from aiohttp import ClientSession, ClientTimeout, WSMsgType, web

logging.basicConfig(level=logging.INFO, format='%(asctime)s [%(levelname)s] %(message)s')
log = logging.getLogger('lobby')

CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'  # Unambiguous (no 0/O/1/I)
DATA_DIR = Path(os.environ.get('DATA_DIR', '/data'))
RELEASES_DIR = DATA_DIR / 'releases'
CLIENT_LOGS_DIR = DATA_DIR / 'client_logs'
MAX_CLIENT_LOGS = 100
MAX_CLIENT_LOG_BYTES = 512 * 1024
SERVER_CURRENT = DATA_DIR / 'server_current.pck'
GODOT_BIN = os.environ.get('GODOT_BIN', '/usr/local/bin/godot-headless')
PORT = int(os.environ.get('PORT', '8080'))
MAX_ROOMS = int(os.environ.get('MAX_ROOMS', '4'))
ROOM_IDLE_SECONDS = int(os.environ.get('ROOM_IDLE_SECONDS', '180'))
GITHUB_REPO = os.environ.get('GITHUB_REPO', 'Dudeltron14/break-lock-windows').strip('/')
GITHUB_SERVER_TAG = os.environ.get('GITHUB_SERVER_TAG', 'server-latest').strip()
GITHUB_TOKEN = os.environ.get('GITHUB_TOKEN', '').strip()
RELEASES_REDIRECT_URL = os.environ.get(
    'RELEASES_REDIRECT_URL',
    f'https://github.com/{GITHUB_REPO}/releases/latest',
).strip()
UPDATE_SECRET = os.environ.get('UPDATE_SECRET', '')
POLL_INTERVAL_SECONDS = int(os.environ.get('POLL_INTERVAL_SECONDS', '300'))
PUBLIC_ORIGIN = os.environ.get('PUBLIC_ORIGIN', '').rstrip('/')


@dataclass
class Room:
    code: str
    port: int
    version: str
    pck_path: Path
    proc: asyncio.subprocess.Process | None = None
    created_at: float = field(default_factory=time.monotonic)
    last_active: float = field(default_factory=time.monotonic)
    clients: int = 0


class LobbyState:
    def __init__(self) -> None:
        self.rooms: dict[str, Room] = {}
        self.current_version: str = ''
        self.update_lock = asyncio.Lock()
        self.next_port = 9100
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        RELEASES_DIR.mkdir(parents=True, exist_ok=True)
        CLIENT_LOGS_DIR.mkdir(parents=True, exist_ok=True)
        self._log_rate: dict[str, float] = {}
        self._load_existing_version()

    def _load_existing_version(self) -> None:
        ver_file = DATA_DIR / 'current_version.txt'
        if ver_file.is_file():
            self.current_version = ver_file.read_text(encoding='utf-8').strip()

    def _alloc_code(self) -> str:
        for _ in range(100):
            code = ''.join(secrets.choice(CODE_ALPHABET) for _ in range(5))
            if code not in self.rooms:
                return code
        raise RuntimeError('Unable to allocate unique room code')

    def _alloc_port(self) -> int:
        used = {r.port for r in self.rooms.values()}
        for _ in range(100):
            p = self.next_port
            self.next_port = 9100 if self.next_port >= 9199 else self.next_port + 1
            if p not in used:
                return p
        raise RuntimeError('No internal WebSocket ports available')

    async def create_room(self) -> Room:
        if len(self.rooms) >= MAX_ROOMS:
            raise web.HTTPServiceUnavailable(text=f'Server at capacity ({MAX_ROOMS} active rooms). Try again shortly.')
        if not SERVER_CURRENT.exists():
            raise web.HTTPServiceUnavailable(text='Dedicated server pack not yet downloaded. Waiting for release sync.')
        code = self._alloc_code()
        port = self._alloc_port()
        pck = SERVER_CURRENT.resolve()
        # Godot resolves /proc/self/exe (following symlinks), so place a real copy of the runtime beside server.pck
        # (also enables graceful drain across two different server.pck versions simultaneously).
        runner = pck.with_suffix('')
        if runner.is_symlink():
            runner.unlink()
        if not runner.exists():
            shutil.copy2(GODOT_BIN, runner)
            runner.chmod(0o755)
        cmd = [
            str(runner), '--headless',
            '--', '--server', f'--port={port}', f'--room-code={code}', '--bind=127.0.0.1',
        ]
        log.info('Spawning room %s on ws://127.0.0.1:%d (version=%s)', code, port, self.current_version or 'local')
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,
        )
        room = Room(code=code, port=port, version=self.current_version, pck_path=pck, proc=proc)
        self.rooms[code] = room
        # Wait up to 25s for the Godot WebSocket server to listen on 127.0.0.1:<port>
        deadline = time.monotonic() + 25.0
        ready = False
        while time.monotonic() < deadline:
            if proc.returncode is not None:
                break
            try:
                _, writer = await asyncio.open_connection('127.0.0.1', port)
                writer.close()
                await writer.wait_closed()
                ready = True
                break
            except OSError:
                await asyncio.sleep(0.15)
        if not ready:
            await self.close_room(code, reason='startup timeout')
            raise web.HTTPBadGateway(text='Room server failed to start in time.')
        asyncio.create_task(self._drain_proc_logs(room))
        return room

    async def _drain_proc_logs(self, room: Room) -> None:
        if not room.proc or not room.proc.stdout:
            return
        try:
            async for raw in room.proc.stdout:
                line = raw.decode('utf-8', errors='replace').rstrip()
                if line:
                    log.info('[room %s] %s', room.code, line)
        except Exception:
            pass

    async def close_room(self, code: str, reason: str = 'idle') -> None:
        room = self.rooms.pop(code, None)
        if not room:
            return
        log.info('Closing room %s (%s)', code, reason)
        if room.proc and room.proc.returncode is None:
            room.proc.terminate()
            try:
                await asyncio.wait_for(room.proc.wait(), timeout=5.0)
            except asyncio.TimeoutError:
                room.proc.kill()
                await room.proc.wait()
        self.prune_unused_releases()

    def prune_unused_releases(self) -> None:
        """Delete old release directories once no active room uses them (keeps disk <500 MB)."""
        in_use = {self.current_version}
        for r in self.rooms.values():
            if r.version:
                in_use.add(r.version)
        for child in RELEASES_DIR.iterdir():
            if child.is_dir() and child.name not in in_use:
                log.info('Pruning drained release directory: %s', child.name)
                shutil.rmtree(child, ignore_errors=True)

    async def sync_latest_release(self, force: bool = False) -> dict:
        async with self.update_lock:
            api_url = f'https://api.github.com/repos/{GITHUB_REPO}/releases/tags/{GITHUB_SERVER_TAG}'
            api_headers = {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'BreakLock-LobbyServer/2.0',
            }
            dl_headers = {'User-Agent': 'BreakLock-LobbyServer/2.0'}
            if GITHUB_TOKEN:
                api_headers['Authorization'] = f'Bearer {GITHUB_TOKEN}'
                dl_headers['Authorization'] = f'Bearer {GITHUB_TOKEN}'
            async with ClientSession(timeout=ClientTimeout(total=600)) as sess:
                async with sess.get(api_url, headers=api_headers) as resp:
                    if resp.status == 404:
                        return {'updated': False, 'reason': f'release tag {GITHUB_SERVER_TAG} not found'}
                    resp.raise_for_status()
                    rel = await resp.json()

                assets = rel.get('assets') or []
                srv_asset = next(
                    (a for a in assets if '-Server-' in str(a.get('name', '')) and str(a.get('name', '')).endswith('.pck')),
                    None,
                )
                if not srv_asset:
                    return {'updated': False, 'reason': 'release has no Linux Server .pck asset yet'}

                asset_name = str(srv_asset['name'])
                version_id = asset_name[:-4] if asset_name.endswith('.pck') else asset_name
                if not force and version_id == self.current_version and SERVER_CURRENT.exists():
                    return {'updated': False, 'version': version_id, 'reason': 'already up to date'}

                target_dir = RELEASES_DIR / version_id
                stage_dir = RELEASES_DIR / f'.stage-{version_id}-{int(time.time())}'
                stage_dir.mkdir(parents=True, exist_ok=True)
                try:
                    await _download_file(sess, str(srv_asset['browser_download_url']), stage_dir / 'server.pck', dl_headers)
                    if target_dir.exists():
                        shutil.rmtree(target_dir, ignore_errors=True)
                    stage_dir.rename(target_dir)
                except Exception:
                    shutil.rmtree(stage_dir, ignore_errors=True)
                    raise

                # Atomic symlink swap for newly created rooms; active rooms drain gracefully
                if (target_dir / 'server.pck').is_file():
                    _atomic_symlink(target_dir / 'server.pck', SERVER_CURRENT)
                self.current_version = version_id
                (DATA_DIR / 'current_version.txt').write_text(version_id, encoding='utf-8')
                self.prune_unused_releases()
                log.info('Updated to %s (active rooms draining: %d)', version_id, len(self.rooms))
                return {'updated': True, 'version': version_id, 'draining_rooms': len(self.rooms)}


async def _download_file(sess: ClientSession, url: str, dest: Path, headers: dict) -> None:
    log.info('Downloading %s -> %s', url, dest.name)
    async with sess.get(url, headers=headers) as resp:
        resp.raise_for_status()
        with dest.open('wb') as f:
            async for chunk in resp.content.iter_chunked(1024 * 256):
                f.write(chunk)


def _atomic_symlink(target: Path, link_path: Path) -> None:
    tmp_link = link_path.parent / f'.tmp-{link_path.name}-{secrets.token_hex(4)}'
    if tmp_link.exists() or tmp_link.is_symlink():
        tmp_link.unlink()
    os.symlink(target, tmp_link)
    os.replace(tmp_link, link_path)


def _request_origin(request: web.Request) -> str:
    if PUBLIC_ORIGIN:
        return PUBLIC_ORIGIN
    proto = request.headers.get('X-Forwarded-Proto', request.scheme)
    host = request.headers.get('X-Forwarded-Host', request.host)
    return f'{proto}://{host}'


def create_app(state: LobbyState | None = None) -> web.Application:
    st = state or LobbyState()
    app = web.Application()
    app['state'] = st

    async def handle_health(_req: web.Request) -> web.Response:
        return web.json_response({
            'ok': True,
            'version': st.current_version or 'uninitialized',
            'active_rooms': len(st.rooms),
            'max_rooms': MAX_ROOMS,
            'server_ready': SERVER_CURRENT.exists(),
        })

    async def handle_create_room(req: web.Request) -> web.Response:
        room = await st.create_room()
        origin = _request_origin(req)
        ws_base = origin.replace('https://', 'wss://').replace('http://', 'ws://')
        return web.json_response({
            'code': room.code,
            'ws_url': f'{ws_base}/ws/{room.code}',
            'invite_url': f'{origin}/?room={room.code}',
            'version': room.version,
        })

    async def handle_get_room(req: web.Request) -> web.Response:
        code = req.match_info['code'].strip().upper()
        room = st.rooms.get(code)
        if not room:
            raise web.HTTPNotFound(text=f'Room {code} not found')
        return web.json_response({
            'code': room.code,
            'clients': room.clients,
            'version': room.version,
        })

    async def handle_ws_proxy(req: web.Request) -> web.StreamResponse:
        code = req.match_info['code'].strip().upper()
        room = st.rooms.get(code)
        if not room:
            raise web.HTTPNotFound(text=f'Room {code} not found')
        proto_hdr = req.headers.get('Sec-WebSocket-Protocol', '')
        protos = [p.strip() for p in proto_hdr.split(',') if p.strip()]
        client_ws = web.WebSocketResponse(max_msg_size=8 * 1024 * 1024, protocols=protos)
        await client_ws.prepare(req)
        room.clients += 1
        room.last_active = time.monotonic()
        try:
            async with ClientSession() as sess:
                async with sess.ws_connect(f'ws://127.0.0.1:{room.port}', max_msg_size=8 * 1024 * 1024, protocols=protos) as backend_ws:
                    async def c2b() -> None:
                        async for msg in client_ws:
                            room.last_active = time.monotonic()
                            if msg.type == WSMsgType.BINARY:
                                await backend_ws.send_bytes(msg.data)
                            elif msg.type == WSMsgType.TEXT:
                                await backend_ws.send_str(msg.data)
                            elif msg.type in (WSMsgType.CLOSE, WSMsgType.ERROR):
                                break

                    async def b2c() -> None:
                        async for msg in backend_ws:
                            room.last_active = time.monotonic()
                            if msg.type == WSMsgType.BINARY:
                                await client_ws.send_bytes(msg.data)
                            elif msg.type == WSMsgType.TEXT:
                                await client_ws.send_str(msg.data)
                            elif msg.type in (WSMsgType.CLOSE, WSMsgType.ERROR):
                                break

                    t1 = asyncio.create_task(c2b())
                    t2 = asyncio.create_task(b2c())
                    done, pending = await asyncio.wait({t1, t2}, return_when=asyncio.FIRST_COMPLETED)
                    for p in pending:
                        p.cancel()
        except Exception as exc:
            log.warning('WS proxy error for room %s: %s', code, exc)
        finally:
            room.clients = max(0, room.clients - 1)
            room.last_active = time.monotonic()
            await client_ws.close()
        return client_ws

    def _require_admin_auth(req: web.Request, raw_body: bytes = b'') -> None:
        if not UPDATE_SECRET:
            return
        auth_hdr = req.headers.get('Authorization', '')
        sig_hdr = req.headers.get('X-Update-Signature', '')
        expected_sig = 'sha256=' + hmac.new(UPDATE_SECRET.encode('utf-8'), raw_body, hashlib.sha256).hexdigest()
        bearer_ok = hmac.compare_digest(auth_hdr, f'Bearer {UPDATE_SECRET}')
        sig_ok = hmac.compare_digest(sig_hdr, expected_sig)
        if not (bearer_ok or sig_ok):
            raise web.HTTPUnauthorized(text='Invalid update signature/token')

    async def handle_admin_update(req: web.Request) -> web.Response:
        raw = await req.read()
        _require_admin_auth(req, raw)
        result = await st.sync_latest_release(force=False)
        return web.json_response(result)

    async def handle_upload_client_log(req: web.Request) -> web.Response:
        client_ip = (req.headers.get('CF-Connecting-IP') or req.headers.get('X-Forwarded-For') or req.remote or 'unknown').split(',')[0].strip()
        now = time.monotonic()
        if now - st._log_rate.get(client_ip, 0.0) < 8.0:
            raise web.HTTPTooManyRequests(text='Please wait a few seconds before uploading another log.')
        st._log_rate[client_ip] = now
        raw = await req.read()
        if len(raw) > MAX_CLIENT_LOG_BYTES:
            raw = raw[-MAX_CLIENT_LOG_BYTES:]
        callsign, version, room_code, reason, gpu, log_body = 'pilot', 'unknown', 'none', 'auto', '', ''
        try:
            import json as _json
            parsed = _json.loads(raw.decode('utf-8', errors='replace'))
            if isinstance(parsed, dict):
                callsign = str(parsed.get('callsign', 'pilot'))
                version = str(parsed.get('version', 'unknown'))
                room_code = str(parsed.get('room_code', '') or 'none')
                reason = str(parsed.get('reason', 'auto'))
                gpu = str(parsed.get('gpu', ''))
                log_body = str(parsed.get('log', ''))
            else:
                log_body = raw.decode('utf-8', errors='replace')
        except Exception:
            log_body = raw.decode('utf-8', errors='replace')
        safe_cs = re.sub(r'[^A-Za-z0-9_-]+', '_', callsign).strip('_')[:20] or 'pilot'
        safe_rm = re.sub(r'[^A-Za-z0-9_-]+', '_', room_code).strip('_')[:10] or 'none'
        ts = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S')
        fname = f'{ts}_{safe_cs}_{safe_rm}_{secrets.token_hex(2)}.log'
        header = (
            f'=== BREAK LOCK CLIENT LOG ===\n'
            f'Timestamp: {ts} UTC\n'
            f'Callsign:  {callsign}\n'
            f'Version:   {version}\n'
            f'Room:      {room_code}\n'
            f'Reason:    {reason}\n'
            f'GPU:       {gpu}\n'
            f'=============================\n\n'
        )
        CLIENT_LOGS_DIR.mkdir(parents=True, exist_ok=True)
        (CLIENT_LOGS_DIR / fname).write_text(header + log_body, encoding='utf-8', errors='replace')
        # Keep only the newest MAX_CLIENT_LOGS files
        files = sorted(CLIENT_LOGS_DIR.glob('*.log'), key=lambda p: p.stat().st_mtime, reverse=True)
        for old in files[MAX_CLIENT_LOGS:]:
            old.unlink(missing_ok=True)
        log.info('Saved client log %s (%d bytes, reason=%s)', fname, len(log_body), reason)
        return web.json_response({'ok': True, 'file': fname})

    async def handle_list_client_logs(req: web.Request) -> web.Response:
        _require_admin_auth(req)
        CLIENT_LOGS_DIR.mkdir(parents=True, exist_ok=True)
        files = sorted(CLIENT_LOGS_DIR.glob('*.log'), key=lambda p: p.stat().st_mtime, reverse=True)
        items = [{'file': p.name, 'bytes': p.stat().st_size} for p in files]
        return web.json_response({'count': len(items), 'logs': items})

    async def handle_get_client_log(req: web.Request) -> web.Response:
        _require_admin_auth(req)
        name = req.match_info['name']
        if not re.fullmatch(r'[A-Za-z0-9_.-]+\.log', name):
            raise web.HTTPBadRequest(text='Invalid log filename')
        target = (CLIENT_LOGS_DIR / name).resolve()
        if target.parent != CLIENT_LOGS_DIR.resolve() or not target.is_file():
            raise web.HTTPNotFound(text='Log not found')
        return web.Response(text=target.read_text(encoding='utf-8', errors='replace'), content_type='text/plain')

    async def handle_static(_req: web.Request) -> web.StreamResponse:
        raise web.HTTPFound(location=RELEASES_REDIRECT_URL)

    async def background_tasks(app_ref: web.Application) -> None:
        async def reaper_loop() -> None:
            while True:
                await asyncio.sleep(15)
                now = time.monotonic()
                for code, room in list(st.rooms.items()):
                    if room.proc and room.proc.returncode is not None:
                        await st.close_room(code, reason=f'process exited ({room.proc.returncode})')
                    elif room.clients <= 0 and (now - room.last_active) >= ROOM_IDLE_SECONDS:
                        await st.close_room(code, reason=f'idle > {ROOM_IDLE_SECONDS}s')

        async def poll_loop() -> None:
            while True:
                try:
                    await st.sync_latest_release(force=False)
                except Exception as exc:
                    log.warning('Fallback release sync error: %s', exc)
                await asyncio.sleep(POLL_INTERVAL_SECONDS)

        app_ref['reaper'] = asyncio.create_task(reaper_loop())
        app_ref['poller'] = asyncio.create_task(poll_loop())

    async def cleanup_tasks(app_ref: web.Application) -> None:
        for key in ('reaper', 'poller'):
            task = app_ref.get(key)
            if task:
                task.cancel()
        for code in list(st.rooms.keys()):
            await st.close_room(code, reason='shutdown')

    app.on_startup.append(background_tasks)
    app.on_cleanup.append(cleanup_tasks)

    app.router.add_get('/health', handle_health)
    app.router.add_post('/api/rooms', handle_create_room)
    app.router.add_get('/api/rooms/{code}', handle_get_room)
    app.router.add_get('/ws/{code}', handle_ws_proxy)
    app.router.add_post('/api/admin/update', handle_admin_update)
    app.router.add_post('/api/client-logs', handle_upload_client_log)
    app.router.add_get('/api/admin/logs', handle_list_client_logs)
    app.router.add_get('/api/admin/logs/{name}', handle_get_client_log)
    app.router.add_get('/', handle_static)
    app.router.add_get('/{tail:.*}', handle_static)
    return app


if __name__ == '__main__':
    web.run_app(create_app(), host='0.0.0.0', port=PORT)
