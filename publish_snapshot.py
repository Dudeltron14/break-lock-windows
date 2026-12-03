"""Copy allowlisted tracked Godot inputs from a specific immutable commit."""
import io
import subprocess

# Scheduled-task runs must never flash console windows (git/curl/python children are all console apps).
_NOWINDOW = subprocess.CREATE_NO_WINDOW
import tarfile
from pathlib import Path, PurePosixPath

# Only Godot inputs; no credentials, Python tools, documentation, or project cache.
EXTENSIONS = {'.godot', '.cfg', '.gd', '.uid', '.tscn', '.tres', '.res',
              '.gdshader', '.gdshaderinc', '.glb', '.gltf', '.png', '.jpg',
              '.jpeg', '.webp', '.svg', '.wav', '.ogg', '.mp3', '.import',
              '.ttf', '.otf', '.woff', '.woff2', '.json', '.bin'}

def snapshot(repo, commit, dest):
    repo, dest = Path(repo), Path(dest)
    resolved = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', '--verify', commit + '^{commit}'], text=True, creationflags=_NOWINDOW).strip()
    if resolved != commit:
        raise ValueError('commit must be a full object ID')
    # Stream large city meshes rather than loading the whole archive into RAM.
    import tempfile
    with tempfile.TemporaryFile() as data:
        subprocess.run(['git', '-C', str(repo), 'archive', '--format=tar', commit, '--', 'game'], stdout=data, check=True, timeout=900, creationflags=_NOWINDOW)
        data.seek(0)
        with tarfile.open(fileobj=data) as archive:
            _extract(archive, dest)
    if not (dest / 'project.godot').is_file():
        raise ValueError('snapshot is missing project.godot')

def optimize_cities(repo, commit, project):
    import sys
    import tempfile
    project = Path(project)
    cities = [project / 'maps' / city / 'city.glb' for city in ('new_york', 'tokyo', 'chicago') if (project / 'maps' / city / 'city.glb').is_file()]
    if not cities:
        return
    optimizer = subprocess.check_output(['git', '-C', str(repo), 'show', commit + ':optimize_city.py'], timeout=30, creationflags=_NOWINDOW)
    with tempfile.TemporaryDirectory(dir=project.parent) as tmp:
        script = Path(tmp) / 'optimize_city.py'
        script.write_bytes(optimizer)
        for city in cities:
            original = digest(city)
            subprocess.run([sys.executable, str(script), str(city)], check=True, timeout=900, creationflags=_NOWINDOW)
            if not city.is_file() or digest(city) == original:
                raise RuntimeError(f'city optimizer did not change {city}')


def _extract(archive, dest):
    benched_cities = {'new_york', 'tokyo', 'chicago'}
    for item in archive:
        path = PurePosixPath(item.name)
        if not item.isfile() or len(path.parts) < 2 or path.parts[0] != 'game':
            continue
        relative = path.parts[1:]
        if len(relative) >= 2 and relative[0] == 'maps' and relative[1] in benched_cities:
            continue
        if any(p in ('.', '..', '.godot') or '\\' in p or ':' in p for p in relative) or path.suffix.lower() not in EXTENSIONS:
            continue
        target = dest.joinpath(*relative)
        target.parent.mkdir(parents=True, exist_ok=True)
        with archive.extractfile(item) as source, target.open('wb') as output:
            while chunk := source.read(1024 * 1024):
                output.write(chunk)


def digest(path):
    import hashlib
    h = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def public_check(base, name, expected):
    import hashlib
    import subprocess
    from urllib.parse import quote
    url = base.rstrip('/') + '/' + quote(name)
    suffix = expected[1] if name == 'index.html' else expected
    proc = subprocess.Popen(['curl', '-fsSL', '--connect-timeout', '30', '--max-time', '3600', url + '?verify=' + suffix], stdout=subprocess.PIPE, stderr=subprocess.PIPE, creationflags=_NOWINDOW)
    if name == 'index.html':
        import re
        filename, sha = expected
        output, error = proc.communicate(timeout=90)
        if proc.returncode:
            raise RuntimeError('public page request failed')
        page = output.decode('utf-8')
        if not re.search(r'href=["\']' + re.escape(filename) + r'["\']', page) or sha not in page:
            raise RuntimeError('public page does not advertise candidate and hash')
        return
    h = hashlib.sha256()
    for chunk in iter(lambda: proc.stdout.read(1024 * 1024), b''):
        h.update(chunk)
    error = proc.stderr.read()
    if proc.wait() != 0:
        raise RuntimeError('public artifact request failed')
    if h.hexdigest() != expected:
        raise RuntimeError('public content hash mismatch')


def atomic_bytes(path, data):
    import os
    import tempfile
    path = Path(path)
    fd, tmp = tempfile.mkstemp(prefix='.publish-', dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(data)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)


def already_published(release, commit):
    import re
    release = Path(release)
    name = 'SkylineRally-Windows-' + commit + '.zip'
    try:
        page = (release / 'index.html').read_text(encoding='utf-8')
        sha = re.search(r'ZIP SHA-256: <code>([0-9a-fA-F]{64})', page)
        return ('href="' + name + '"') in page and bool(sha) and digest(release / name) == sha.group(1).lower()
    except OSError:
        return False


def publish(release, artifact, commit, head, verify):
    import os
    import re
    import shutil
    import tempfile
    release, artifact = Path(release), Path(artifact)
    if head() != commit:
        raise RuntimeError('HEAD changed during build')
    name = 'SkylineRally-Windows-' + commit + '.zip'
    target = release / name
    sha = digest(artifact)
    created = False
    page_changed = False
    old_page = (release / 'index.html').read_bytes()
    try:
        if target.exists():
            if digest(target) != sha: raise RuntimeError('versioned artifact already exists with different content')
        else:
            fd, temp = tempfile.mkstemp(prefix='.publish-', dir=release)
            try:
                with os.fdopen(fd, 'wb') as out, artifact.open('rb') as src:
                    shutil.copyfileobj(src, out, 1024 * 1024)
                os.replace(temp, target)
                created = True
            finally:
                if os.path.exists(temp): os.unlink(temp)
        verify(name, sha)
        if head() != commit: raise RuntimeError('HEAD changed during publication')
        text = old_page.decode('utf-8')
        page, n1 = re.subn(r'SkylineRally-Windows-[A-Za-z0-9]+\.zip', name, text)
        page, n2 = re.subn(r'(?<=ZIP SHA-256: <code>)[0-9a-fA-F]{64}', sha, page)
        # Show the build's last-update timestamp (zip mtime, UTC) on the download page.
        from datetime import datetime, timezone
        updated = datetime.fromtimestamp(target.stat().st_mtime, timezone.utc).strftime('%Y-%m-%d %H:%M UTC')
        if 'Last updated:' in page:
            page, n3 = re.subn(r'Last updated: [^<]+', 'Last updated: ' + updated, page)
        else:
            page, n3 = re.subn(r'(ZIP SHA-256: <code>[0-9a-fA-F]{64}</code></small></p>)',
                                   r'\1\n  <p><small>Last updated: ' + updated + '</small></p>', page, count=1)
            if not n3: raise RuntimeError('unrecognized download page timestamp')
        page = page.replace('Fly a Big Sur gate race through a changing day and night sky.', 'Fly gate races in Big Sur, New York, Tokyo and Chicago through a changing day and night sky.')
        page = page.replace('Play Race → Big Sur course → aircraft → Host or Join', 'Play Race → choose a course → aircraft → Host or Join')
        if not n1 or n2 != 1: raise RuntimeError('unrecognized download page')
        atomic_bytes(release / 'index.html', page.encode('utf-8'))
        page_changed = True
        verify('index.html', (name, sha))
        if head() != commit: raise RuntimeError('HEAD changed during publication')
    except Exception:
        if page_changed:
            atomic_bytes(release / 'index.html', old_page)
        if created:
            target.unlink(missing_ok=True)
        raise
    for old in release.glob('*.zip'):
        if old != target: old.unlink()
    return name, sha


def configure_template(project, template):
    template = Path(template)
    if not template.is_file():
        raise RuntimeError('Godot Windows release template missing')
    preset = Path(project) / 'export_presets.cfg'
    text = preset.read_text(encoding='utf-8')
    old = 'custom_template/release=""'
    if text.count(old) != 1:
        raise RuntimeError('unrecognized Windows export preset')
    preset.write_text(text.replace(old, 'custom_template/release="' + template.as_posix() + '"'), encoding='utf-8')


def run_checked(command, log, timeout):
    with Path(log).open('wb') as output:
        result = subprocess.run(command, stdout=output, stderr=subprocess.STDOUT, timeout=timeout, creationflags=_NOWINDOW)
    text = Path(log).read_text(encoding='utf-8', errors='replace')
    errors = [line.strip() for line in text.splitlines() if 'ERROR:' in line]
    if result.returncode or errors:
        raise RuntimeError(f'Command failed (exit {result.returncode}); log: {log}\n' + '\n'.join(errors[:20]))


def build(repo, commit, godot, work):
    import os
    import zipfile
    work = Path(work)
    project = work / 'project'
    snapshot(repo, commit, project)
    optimize_cities(repo, commit, project)
    # The installed matching Mono template is verified with this GDScript-only game.
    template = Path(os.environ['APPDATA']) / 'Godot/export_templates/4.7.1.stable.mono/windows_release_x86_64.exe'
    configure_template(project, template)
    output = work / 'export'
    output.mkdir()
    exe = output / 'SkylineRally.exe'
    for name, args in (('import', ['--editor', '--import']), ('export', ['--export-release', 'Windows Desktop', str(exe)])):
        run_checked([str(godot), '--headless', '--path', str(project), *args], work / (name + '.log'), 3600)
    if not exe.is_file() or not exe.stat().st_size:
        raise RuntimeError('Godot did not produce an executable')
    archive = work / 'candidate.zip'
    with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True) as z:
        for file in sorted(output.rglob('*')):
            if file.is_file(): z.write(file, file.relative_to(output).as_posix())
        readme = subprocess.check_output(['git', '-C', str(repo), 'show', commit + ':release/README-FRIEND.txt'], timeout=30, creationflags=_NOWINDOW)
        z.writestr('README-FRIEND.txt', readme)
    extracted = work / 'extracted'
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None: raise RuntimeError('ZIP integrity check failed')
        z.extractall(extracted)
    run_checked([str(extracted / 'SkylineRally.exe'), '--headless', '--quit-after', '120'], work / 'smoke.log', 180)
    return archive


def main():
    import argparse
    import contextlib
    import os
    import tempfile
    p = argparse.ArgumentParser(description='Build an immutable committed Godot snapshot; publish only after verification.')
    p.add_argument('--godot', required=True, help='Godot console executable')
    p.add_argument('--commit', help='full commit ID (defaults to HEAD; non-HEAD allowed only in dry run)')
    p.add_argument('--dry-run', action='store_true')
    args = p.parse_args()
    repo = Path(__file__).resolve().parent
    def head():
        return subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True, creationflags=_NOWINDOW).strip()
    commit = args.commit or head()
    if not args.dry_run and commit != head(): raise RuntimeError('publish requires HEAD')
    # ponytail: one machine-wide build per repo; use a queue if throughput matters.
    lock_path = repo / '.git' / 'skyline-publish.lock'
    with open(lock_path, 'a+b') as lock:
        if os.name == 'nt':
            import msvcrt
            lock.seek(0); lock.write(b'0'); lock.flush(); lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if not args.dry_run and already_published(repo / 'release', commit):
            print('Already published:', commit)
            return
        scratch = Path.home() / 'AppData/Local/hermes/cache/scratch'
        scratch.mkdir(parents=True, exist_ok=True)
        tempfile.tempdir = str(scratch)
        import shutil
        tmp = tempfile.mkdtemp(prefix='skyline-build-', dir=scratch)
        try:
            artifact = build(repo, commit, args.godot, tmp)
            print('Build and extracted smoke test passed:', commit, digest(artifact))
            if not args.dry_run:
                name, sha = publish(repo / 'release', artifact, commit, head,
                                    lambda n, h: public_check('https://sky.dudeltron14.win/', n, h))
                print('Published:', name, sha)
        except Exception:
            print('Build failed:', tmp, file=__import__('sys').stderr)
            raise
        finally:
            # Always remove the 2.6 GB build dir: retaining it per failure is what filled the cache (427 dirs / 1.1 TB). Errors are in .git/skyline-publish.log.
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        import sys
        print('Publication failed:', str(exc) if isinstance(exc, (RuntimeError, ValueError)) else type(exc).__name__, file=sys.stderr)
        sys.exit(1)
