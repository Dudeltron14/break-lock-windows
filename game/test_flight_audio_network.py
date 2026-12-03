"""Run with GODOT_BIN=<Godot console executable> python test_crash_network.py."""
import os
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from test_lifecycle import GODOT, PROJECT


def main():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        processes, logs = {}, {}

        def launch(role):
            logs[role] = (directory / (role + '.log')).open('w', encoding='utf-8')
            processes[role] = subprocess.Popen([os.environ.get('GODOT_BIN', GODOT), '--headless', '--path', str(PROJECT), '--script', 'res://test_flight_audio_network_peer.gd', '--', role, str(directory), str(port)], stdout=logs[role], stderr=subprocess.STDOUT)

        def wait(*names):
            deadline = time.monotonic() + 45
            while time.monotonic() < deadline:
                for role, process in processes.items():
                    if process.poll() is not None:
                        raise RuntimeError(f'{role} exited early: {process.returncode}')
                if all((directory / name).exists() for name in names):
                    print('PASS', *names, flush=True)
                    return
                time.sleep(.03)
            raise TimeoutError(str(names))

        def signal(name):
            (directory / name).touch()

        try:
            launch('host')
            wait('host_ready')
            launch('a')
            launch('b')
            wait('host_both', 'a_connected', 'b_connected')
            signal('boundary')
            wait('host_boundary_done')
            signal('check_boundary')
            wait('host_boundary_checked', 'a_boundary_checked', 'b_boundary_checked')
            signal('check_crash')
            signal('crash')
            wait('host_effect_checked', 'a_effect_checked', 'b_effect_checked')
            positions = [tuple(map(float, (directory / (role + '_position')).read_text().split(','))) for role in ('host', 'a', 'b')]
            if any(max(abs(x - y) for x, y in zip(positions[0], pos)) > 0.001 for pos in positions[1:]):
                raise AssertionError(f'crash positions differ: {positions}')
            wait('host_cleaned', 'a_cleaned', 'b_cleaned')
            signal('rejoin')
            wait('a_rejoined_clean')
            signal('finish')
            for role, proc in processes.items():
                if proc.wait(timeout=15):
                    raise RuntimeError(f'{role} failed')
            for role, handle in logs.items():
                handle.flush()
                text = (directory / (role + '.log')).read_text(encoding='utf-8', errors='replace')
                if 'ERROR:' in text or 'SCRIPT ERROR:' in text:
                    raise RuntimeError(f'{role} logged errors')
            print('CRASH NETWORK TEST PASSED')
        finally:
            failed = sys.exc_info()[0] is not None
            for proc in processes.values():
                if proc.poll() is None:
                    proc.terminate()
                    try:
                        proc.wait(timeout=8)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait()
            for handle in logs.values():
                handle.close()
            if failed:
                for role in logs:
                    print(f'\n--- {role} ---\n' + (directory / (role + '.log')).read_text(encoding='utf-8', errors='replace'), file=sys.stderr)


if __name__ == '__main__':
    main()
