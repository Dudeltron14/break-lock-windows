"""Real ENet GUI-host boundary integration: GODOT_BIN=<console executable> python test_boundary_network.py."""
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
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        processes, logs = {}, {}

        def launch(role):
            logs[role] = (directory / (role + '.log')).open('w', encoding='utf-8')
            processes[role] = subprocess.Popen([os.environ.get('GODOT_BIN', GODOT), '--headless', '--path', str(PROJECT), '--script', 'res://test_boundary_network_peer.gd', '--', role, str(directory), str(port)], stdout=logs[role], stderr=subprocess.STDOUT)

        def wait(*names):
            deadline = time.monotonic() + 120
            while time.monotonic() < deadline:
                for role, process in processes.items():
                    if process.poll() is not None:
                        raise RuntimeError(f'{role} exited early: {process.returncode}')
                if all((directory / name).exists() for name in names):
                    print('PASS', *names, flush=True)
                    return
                time.sleep(.05)
            raise TimeoutError(str(names))

        def signal(name):
            (directory / name).touch()

        try:
            launch('host')
            wait('host_ready')
            launch('a')
            launch('b')
            wait('host_both', 'a_id', 'b_id')
            signal('ids')
            wait('host_outside')
            signal('observe_warning')
            wait('a_warning_checked', 'b_warning_checked')
            signal('return')
            wait('host_returned')
            signal('observe_cancel')
            wait('a_cancel_checked', 'b_cancel_checked')
            signal('observe_expiry')
            signal('expire')
            wait('host_expired', 'a_snap_checked', 'b_snap_checked')
            signal('host_warning')
            wait('host_warning_checked')
            signal('finish')
            for role, proc in processes.items():
                if proc.wait(timeout=20):
                    raise RuntimeError(f'{role} failed')
            for role, handle in logs.items():
                handle.flush()
                text = (directory / (role + '.log')).read_text(encoding='utf-8', errors='replace')
                if 'ERROR:' in text or 'WARNING:' in text:
                    raise RuntimeError(f'{role} logged errors or warnings')
            print('BOUNDARY NETWORK TEST PASSED')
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
