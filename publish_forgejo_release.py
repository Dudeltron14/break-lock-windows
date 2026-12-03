"""Publish verified Windows build ZIPs from release/ to Forgejo Releases."""
from __future__ import annotations

import base64
import contextlib
import hashlib
import json
import re
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

_NOWINDOW = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
USER_AGENT = 'SkylineRallyPublisher/1.0'
TUNNEL_SSH_TARGET = 'doodle@192.168.4.64'
TUNNEL_REMOTE_ADDR = '172.18.0.2:3000'


def _resolve_forgejo_container_ip() -> str:
    try:
        out = subprocess.check_output(
            [
                'ssh', '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes',
                '-o', 'ConnectTimeout=10', TUNNEL_SSH_TARGET,
                "docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' fish-game-forgejo-1",
            ],
            text=True,
            timeout=15,
            creationflags=_NOWINDOW,
        ).strip()
        for ip in out.split():
            if ip.count('.') == 3:
                return f'{ip}:3000'
    except Exception:
        pass
    return TUNNEL_REMOTE_ADDR


@contextlib.contextmanager
def _forgejo_tunnel():
    """Open a temporary local SSH port-forward directly to Forgejo (bypasses Cloudflare's 100 MB upload cap)."""
    remote_addr = _resolve_forgejo_container_ip()
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        port = sock.getsockname()[1]
    tunnel = subprocess.Popen(
        [
            'ssh', '-N', '-L', f'127.0.0.1:{port}:{remote_addr}',
            '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes',
            '-o', 'ExitOnForwardFailure=yes', '-o', 'ServerAliveInterval=30',
            '-o', 'ServerAliveCountMax=3', TUNNEL_SSH_TARGET,
        ],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=_NOWINDOW,
    )
    try:
        for _ in range(100):
            if tunnel.poll() is not None:
                raise RuntimeError('Forgejo SSH tunnel failed to start')
            try:
                with socket.create_connection(('127.0.0.1', port), timeout=0.2):
                    break
            except OSError:
                time.sleep(0.1)
        else:
            raise RuntimeError('Forgejo SSH tunnel timed out')
        yield f'http://127.0.0.1:{port}'
    finally:
        tunnel.terminate()
        try:
            tunnel.wait(timeout=10)
        except subprocess.TimeoutExpired:
            tunnel.kill()
            tunnel.wait()


def _git(repo: Path, *args: str) -> str:
    return subprocess.check_output(
        ['git', '-C', str(repo), *args],
        text=True,
        creationflags=_NOWINDOW,
    ).strip()


def _parse_origin(repo: Path) -> tuple[str, str, str]:
    url = _git(repo, 'remote', 'get-url', 'origin')
    parsed = urllib.parse.urlparse(url)
    if not parsed.scheme or not parsed.netloc:
        raise RuntimeError(f'Unsupported origin remote URL: {url}')
    path = parsed.path.strip('/')
    if path.endswith('.git'):
        path = path[:-4]
    parts = path.split('/')
    if len(parts) < 2:
        raise RuntimeError(f'Cannot parse owner/repo from origin URL: {url}')
    base = f'{parsed.scheme}://{parsed.netloc}'
    return base, parts[0], parts[1]


def _auth_header(host: str) -> str:
    out = subprocess.check_output(
        ['git', 'credential', 'fill'],
        input=f'protocol=https\nhost={host}\n\n',
        text=True,
        creationflags=_NOWINDOW,
    )
    kv = dict(line.split('=', 1) for line in out.splitlines() if '=' in line)
    if 'username' not in kv or 'password' not in kv:
        raise RuntimeError(f'Missing git credentials for {host}')
    token = base64.b64encode(f"{kv['username']}:{kv['password']}".encode('utf-8')).decode('ascii')
    return 'Basic ' + token


def _api_json(url: str, auth: str, method: str = 'GET', payload: dict | None = None) -> tuple[int, dict | list | None]:
    headers = {'Authorization': auth, 'User-Agent': USER_AGENT, 'Accept': 'application/json'}
    data = None
    if payload is not None:
        data = json.dumps(payload).encode('utf-8')
        headers['Content-Type'] = 'application/json'
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            body = resp.read().decode('utf-8')
            return resp.status, json.loads(body) if body else None
    except urllib.error.HTTPError as exc:
        if exc.code == 404:
            return 404, None
        detail = exc.read().decode('utf-8', errors='replace')[:400]
        raise RuntimeError(f'Forgejo API {method} {url} failed ({exc.code}): {detail}') from exc


def _sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def _upload_asset(upload_url: str, auth: str, asset_path: Path) -> None:
    # Stream upload via curl so large ZIPs never spike RAM; pass auth via stdin config so it never appears in process args.
    cfg = f'header = "Authorization: {auth}"\nuser-agent = "{USER_AGENT}"\n'
    cmd = [
        'curl', '-fsSL', '--connect-timeout', '30', '--max-time', '1800',
        '-K', '-',
        '-X', 'POST',
        '-F', f'attachment=@{asset_path}',
        upload_url,
    ]
    res = subprocess.run(
        cmd,
        input=cfg,
        text=True,
        capture_output=True,
        timeout=1860,
        creationflags=_NOWINDOW,
    )
    if res.returncode != 0:
        raise RuntimeError(f'Forgejo asset upload failed (exit {res.returncode}): {res.stderr.strip()[:400]}')


def _cleanup_old_build_releases(base: str, owner: str, name: str, auth: str, keep_tag: str) -> None:
    """Delete older automated build-* releases and their tags so only the newest build stays on Forgejo."""
    api_base = f'{base}/api/v1/repos/{owner}/{name}/releases'
    tags_base = f'{base}/api/v1/repos/{owner}/{name}/tags'
    status, releases = _api_json(api_base, auth)
    if status != 200 or not isinstance(releases, list):
        return
    for rel in releases:
        rtag = str(rel.get('tag_name') or '')
        if not rtag.startswith('build-') or rtag == keep_tag:
            continue
        rid = rel.get('id')
        if rid is not None:
            _api_json(f'{api_base}/{int(rid)}', auth, method='DELETE')
        _api_json(f'{tags_base}/{urllib.parse.quote(rtag)}', auth, method='DELETE')
        print(f'Cleaned up old Forgejo build release: {rtag}')


def publish_release(repo: Path, commit: str, zip_path: Path, sha: str | None = None) -> str:
    repo = Path(repo)
    zip_path = Path(zip_path)
    if not zip_path.is_file():
        raise RuntimeError(f'Release ZIP not found: {zip_path}')
    base, owner, name = _parse_origin(repo)
    host = urllib.parse.urlparse(base).netloc
    auth = _auth_header(host)
    short = commit[:7]
    tag = f'build-{short}'
    api_base = f'{base}/api/v1/repos/{owner}/{name}/releases'

    status, rel = _api_json(f'{api_base}/tags/{urllib.parse.quote(tag)}', auth)
    if status == 404 or not isinstance(rel, dict):
        subject = _git(repo, 'show', '-s', '--format=%s', commit)
        built_at = datetime.fromtimestamp(zip_path.stat().st_mtime, timezone.utc).strftime('%Y-%m-%d %H:%M UTC')
        digest = sha or _sha256(zip_path)
        body = (
            f'Automated Windows build for commit `{commit}`.\n\n'
            f'- **Commit:** `{short}` — {subject}\n'
            f'- **Built:** {built_at}\n'
            f'- **File:** `{zip_path.name}` ({zip_path.stat().st_size / (1024 * 1024):.1f} MB)\n'
            f'- **SHA-256:** `{digest}`\n'
        )
        _, rel = _api_json(
            api_base,
            auth,
            method='POST',
            payload={
                'tag_name': tag,
                'target_commitish': commit,
                'name': f'Windows Build {short} — {subject[:72]}',
                'body': body,
                'draft': False,
                'prerelease': False,
            },
        )
        if not isinstance(rel, dict) or 'id' not in rel:
            raise RuntimeError(f'Forgejo did not return release object for {tag}')

    rel_id = int(rel['id'])
    asset_name = f'UrbanAirSuperiority-Windows-{short}.zip'
    expected_size = zip_path.stat().st_size
    for asset in rel.get('assets') or []:
        if asset.get('name') in (asset_name, zip_path.name) and int(asset.get('size', -1)) == expected_size:
            _cleanup_old_build_releases(base, owner, name, auth, tag)
            print(f'Forgejo release already published: {tag} ({asset.get("name")})')
            return str(rel.get('html_url') or f'{base}/{owner}/{name}/releases/tag/{tag}')

    # Large assets (> 90 MB) bypass Cloudflare's 100 MB proxy cap via the private SSH tunnel to Forgejo
    asset_query = f'/api/v1/repos/{owner}/{name}/releases/{rel_id}/assets?name={urllib.parse.quote(asset_name)}'
    if expected_size > 90 * 1024 * 1024:
        with _forgejo_tunnel() as local_base:
            _upload_asset(local_base + asset_query, auth, zip_path)
    else:
        _upload_asset(base + asset_query, auth, zip_path)
    _cleanup_old_build_releases(base, owner, name, auth, tag)
    html_url = str(rel.get('html_url') or f'{base}/{owner}/{name}/releases/tag/{tag}')
    print(f'Published Forgejo release: {tag} ({asset_name}) -> {html_url}')
    return html_url


def sync_latest_release(repo: Path) -> str | None:
    repo = Path(repo)
    commit = _git(repo, 'rev-parse', 'HEAD')
    zip_path = repo / 'release' / f'SkylineRally-Windows-{commit}.zip'
    if not zip_path.is_file():
        return None
    # Verify commit exists on origin/main before tagging a release on Forgejo
    remote_check = subprocess.run(
        ['git', '-C', str(repo), 'branch', '-r', '--contains', commit],
        text=True,
        capture_output=True,
        creationflags=_NOWINDOW,
    )
    if 'origin/main' not in remote_check.stdout:
        print(f'Skipping Forgejo release for {commit[:7]}: not yet pushed to origin/main')
        return None
    sha = None
    index = repo / 'release' / 'index.html'
    if index.is_file():
        m = re.search(r'ZIP SHA-256: <code>([0-9a-fA-F]{64})', index.read_text(encoding='utf-8', errors='replace'))
        if m:
            sha = m.group(1).lower()
    return publish_release(repo, commit, zip_path, sha=sha)


if __name__ == '__main__':
    try:
        repo_dir = Path(__file__).resolve().parent
        sync_latest_release(repo_dir)
    except Exception as exc:
        print('Forgejo release publication failed:', exc, file=sys.stderr)
        sys.exit(1)
