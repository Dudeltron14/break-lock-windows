import subprocess
import tempfile
import unittest
from pathlib import Path

from publish_snapshot import snapshot

class SnapshotTest(unittest.TestCase):
    def test_committed_allowlist_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); repo = root / 'repo'; repo.mkdir()
            def git(*args):
                return subprocess.check_output(['git', '-C', str(repo), *args], text=True).strip()
            git('init', '-q'); git('config', 'user.email', 'test@example.invalid'); git('config', 'user.name', 'Test')
            (repo / 'game/city_maps').mkdir(parents=True)
            (repo / 'game/project.godot').write_text('committed')
            (repo / 'game/city_maps/city.glb').write_bytes(b'mesh')
            (repo / 'game/secret.env').write_text('secret')
            git('add', '.'); git('commit', '-qm', 'fixture'); commit = git('rev-parse', 'HEAD')
            (repo / 'game/project.godot').write_text('dirty')
            (repo / 'game/new.gd').write_text('untracked')
            dest = root / 'snapshot'; snapshot(repo, commit, dest)
            self.assertEqual((dest / 'project.godot').read_text(), 'committed')
            self.assertEqual((dest / 'city_maps/city.glb').read_bytes(), b'mesh')
            self.assertFalse((dest / 'secret.env').exists())
            self.assertFalse((dest / 'new.gd').exists())

class OptimizeSnapshotTest(unittest.TestCase):
    def test_committed_optimizer_changes_only_staged_city_copies(self):
        from publish_snapshot import optimize_cities
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); repo = root / 'repo'; repo.mkdir()
            def git(*args):
                return subprocess.check_output(['git', '-C', str(repo), *args], text=True).strip()
            git('init', '-q'); git('config', 'user.email', 'test@example.invalid'); git('config', 'user.name', 'Test')
            (repo / 'game').mkdir(); (repo / 'game/project.godot').write_text('fixture')
            cities = ('new_york', 'tokyo', 'chicago')
            for city in cities:
                path = repo / 'game/maps' / city / 'city.glb'; path.parent.mkdir(parents=True)
                path.write_bytes(b'original embedded image')
            script = repo / 'optimize_city.py'
            script.write_text('import pathlib, sys\np = pathlib.Path(sys.argv[1])\np.write_bytes(p.read_bytes().replace(b"original embedded image", b"optimized"))\n')
            git('add', '.'); git('commit', '-qm', 'fixture'); commit = git('rev-parse', 'HEAD')
            script.write_text('raise RuntimeError("working tree must not run")\n')
            dest = root / 'project'; snapshot(repo, commit, dest)
            optimize_cities(repo, commit, dest)
            for city in cities:
                self.assertEqual((dest / 'maps' / city / 'city.glb').read_bytes(), b'optimized')
                self.assertEqual((repo / 'game/maps' / city / 'city.glb').read_bytes(), b'original embedded image')

    def test_build_exports_optimized_copies_not_originals(self):
        import os
        import zipfile
        from unittest.mock import patch
        from publish_snapshot import build
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); repo = root / 'repo'; repo.mkdir(); work = root / 'work'; work.mkdir()
            def git(*args):
                return subprocess.check_output(['git', '-C', str(repo), *args], text=True).strip()
            git('init', '-q'); git('config', 'user.email', 'test@example.invalid'); git('config', 'user.name', 'Test')
            (repo / 'game').mkdir(); (repo / 'game/project.godot').write_text('fixture')
            for city in ('new_york', 'tokyo', 'chicago'):
                path = repo / 'game/maps' / city / 'city.glb'; path.parent.mkdir(parents=True); path.write_bytes(b'original image')
            (repo / 'optimize_city.py').write_text('import pathlib, sys\np = pathlib.Path(sys.argv[1])\np.write_bytes(b"optimized")\n')
            (repo / 'release').mkdir(); (repo / 'release/README-FRIEND.txt').write_text('fixture')
            git('add', '.'); git('commit', '-qm', 'fixture'); commit = git('rev-parse', 'HEAD')
            def fake_godot(command, log, timeout):
                if '--export-release' in command:
                    project = Path(command[command.index('--path') + 1])
                    data = b''.join(p.read_bytes() for p in sorted(project.glob('maps/*/city.glb')))
                    Path(command[-1]).write_bytes(data)
            with patch('publish_snapshot.configure_template'), patch('publish_snapshot.run_checked', side_effect=fake_godot), patch.dict(os.environ, {'APPDATA': str(root)}):
                archive = build(repo, commit, 'godot', work)
            with zipfile.ZipFile(archive) as z:
                self.assertEqual(z.read('SkylineRally.exe'), b'optimized' * 3)
                self.assertNotIn(b'original image', z.read('SkylineRally.exe'))

    def test_missing_city_or_failed_or_noop_optimizer_aborts(self):
        from unittest.mock import patch
        from publish_snapshot import optimize_cities
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / 'project'; project.mkdir()
            cities = [project / 'maps' / city / 'city.glb' for city in ('new_york', 'tokyo', 'chicago')]
            with self.assertRaisesRegex(RuntimeError, 'missing a city'):
                optimize_cities(tmp, 'commit', project)
            for city in cities:
                city.parent.mkdir(parents=True); city.write_bytes(b'original')
            for script in (b'raise SystemExit(1)', b'pass'):
                with self.subTest(script=script), patch('publish_snapshot.subprocess.check_output', return_value=script):
                    with self.assertRaises((RuntimeError, subprocess.CalledProcessError)):
                        optimize_cities(tmp, 'commit', project)

class ExportTemplateTest(unittest.TestCase):
    def test_custom_template_is_applied_to_snapshot_only(self):
        from publish_snapshot import configure_template
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            preset = root / 'export_presets.cfg'
            preset.write_text('[preset.0.options]\ncustom_template/release=""\n')
            template = root / 'windows_release_x86_64.exe'
            template.write_bytes(b'MZ')
            configure_template(root, template)
            self.assertIn('custom_template/release="' + template.as_posix() + '"', preset.read_text())

    def test_failed_build_command_retains_log_and_reports_diagnostic(self):
        import sys
        from publish_snapshot import run_checked
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / 'godot.log'
            with self.assertRaisesRegex(RuntimeError, 'ERROR: deliberate diagnostic'):
                run_checked([sys.executable, '-c', "print('ERROR: deliberate diagnostic')"], log, 30)
            self.assertIn('ERROR: deliberate diagnostic', log.read_text())

class PublicationTest(unittest.TestCase):
    def test_current_release_skips_only_matching_commit_and_hash(self):
        import hashlib
        from publish_snapshot import already_published
        with tempfile.TemporaryDirectory() as tmp:
            release = Path(tmp)
            commit = 'c' * 40
            name = 'SkylineRally-Windows-' + commit + '.zip'
            (release / name).write_bytes(b'candidate')
            sha = hashlib.sha256(b'candidate').hexdigest()
            (release / 'index.html').write_text('<a href="' + name + '">download</a> ZIP SHA-256: <code>' + sha + '</code>')
            self.assertTrue(already_published(release, commit))
            (release / name).write_bytes(b'corrupted')
            self.assertFalse(already_published(release, commit))

    def test_stale_commit_never_changes_page(self):
        from publish_snapshot import publish
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); release = root / 'release'; release.mkdir()
            (release / 'index.html').write_text('old')
            artifact = root / 'new.zip'; artifact.write_bytes(b'new')
            with self.assertRaises(RuntimeError):
                publish(release, artifact, 'a' * 40, lambda: 'b' * 40, None)
            self.assertEqual((release / 'index.html').read_text(), 'old')
            self.assertEqual(list(release.glob('*.zip')), [])

    def test_failed_public_verification_preserves_old_release(self):
        from publish_snapshot import publish
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); release = root / 'release'; release.mkdir()
            (release / 'index.html').write_text('old')
            (release / 'old.zip').write_bytes(b'old')
            artifact = root / 'new.zip'; artifact.write_bytes(b'new')
            def fail(*args): raise RuntimeError('unreachable')
            with self.assertRaises(RuntimeError):
                publish(release, artifact, 'a' * 40, lambda: 'a' * 40, fail)
            self.assertEqual((release / 'index.html').read_text(), 'old')
            self.assertEqual((release / 'old.zip').read_bytes(), b'old')

    def test_page_verification_failure_rolls_back(self):
        from publish_snapshot import publish
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); release = root / 'release'; release.mkdir()
            old = '<a href="SkylineRally-Windows-old.zip">download</a> ZIP SHA-256: <code>' + 'a' * 64 + '</code>'
            (release / 'index.html').write_text(old)
            (release / 'old.zip').write_bytes(b'old')
            artifact = root / 'new.zip'; artifact.write_bytes(b'new')
            def verify(name, expected):
                if name == 'index.html': raise RuntimeError('page unavailable')
            with self.assertRaises(RuntimeError):
                publish(release, artifact, 'b' * 40, lambda: 'b' * 40, verify)
            self.assertEqual((release / 'index.html').read_text(), old)
            self.assertEqual([p.name for p in release.glob('*.zip')], ['old.zip'])

if __name__ == '__main__': unittest.main()
