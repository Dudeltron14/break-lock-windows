"""Graphical host and two real ENet clients; no position injection."""
import os
import re
import subprocess
import tempfile
import time
from pathlib import Path

project = Path(__file__).resolve().parent
godot = Path.home() / 'Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64.exe'
city = os.environ.get('CITY_TEST_MAP', 'new_york')
processes = []
scratch = Path.home() / 'AppData/Local/hermes/cache/scratch'
scratch.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='skyline-gui-', dir=scratch) as tmp:
    root = Path(tmp)
    logs = [root / f'{i}.log' for i in range(3)]
    handles = [p.open('w', encoding='utf-8') for p in logs]
    def output(i):
        return logs[i].read_text(encoding='utf-8', errors='replace')
    def wait(condition, timeout=300):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            if condition(): return
            if any(p.poll() is not None for p in processes):
                raise AssertionError('peer exited before required marker')
            time.sleep(.25)
        raise AssertionError('timed out waiting for markers')
    try:
        for i in range(3):
            profile = root / f'profile{i}'
            profile.mkdir()
            env = os.environ.copy()
            env.update(APPDATA=str(profile), LOCALAPPDATA=str(profile))
            args = [str(godot), '--path', str(project), '--rendering-method', 'gl_compatibility', '--audio-driver', 'Dummy', '--script', 'res://test_network_gui.gd', '--', f'--map={city}', f'--sync={root.as_posix()}']
            args += ['--host'] if i == 0 else (['--pilot'] if i == 1 else [])
            processes.append(subprocess.Popen(args, stdout=handles[i], stderr=subprocess.STDOUT, env=env))
            if i == 0: wait(lambda: 'GUI_HOST_READY' in output(0))
        wait(lambda: 'GUI_HOST_BOTH clients=2' in output(0) and 'GUI_PILOT_GATE ' in output(0) and all('GUI_CLIENT_READY ' in output(i) for i in (1, 2)))
        host = output(0)
        course = re.search(r'GUI_HOST_READY map=(\S+) course=(.+)', host)
        assert course and course.group(1) == city, host
        pilot = re.search(r'GUI_CLIENT_READY id=(\d+) map=(\S+) course=(.+)', output(1))
        assert pilot and f'GUI_PILOT_GATE id={pilot.group(1)} gate=1 teleports=0' in host, host
        for i in (1, 2):
            client = re.search(r'GUI_CLIENT_READY id=(\d+) map=(\S+) course=(.+)', output(i))
            assert client and client.group(2) == city and client.group(3) == course.group(2), output(i)
        (root / 'exit').touch()
        for p in processes: assert p.wait(timeout=45) == 0
        assert 'GUI_EXIT host' in output(0)
        assert all('GUI_EXIT client' in output(i) for i in (1, 2))
        assert all('ERROR:' not in output(i) and 'SCRIPT ERROR:' not in output(i) for i in range(3))
        for i in range(3):
            print(f'--- peer {i} ---')
            for line in output(i).splitlines():
                if any(s in line for s in ('GUI_', 'GATE_PASSED', 'COURSE_RECEIVED', 'MAP_RECEIVED')): print(line)
        print('GRAPHICAL_NETWORK_TEST PASS')
    finally:
        for p in processes:
            if p.poll() is None:
                p.terminate()
                try: p.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    p.kill()
                    p.wait()
        for handle in handles: handle.close()
        if not all('GUI_EXIT' in output(i) for i in range(3)):
            for i in range(3): print(f'--- peer {i} ---\n{output(i)}')
