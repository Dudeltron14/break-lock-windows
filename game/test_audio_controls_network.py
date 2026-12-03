"""GODOT_BIN=<Godot console> python test_audio_controls_network.py"""
import os
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from test_lifecycle import GODOT, PROJECT


def main():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(('127.0.0.1', 0))
        port = s.getsockname()[1]
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        processes, logs = {}, {}

        def launch(role):
            logs[role] = (directory / (role + '.log')).open('w', encoding='utf-8')
            processes[role] = subprocess.Popen([os.environ.get('GODOT_BIN', GODOT), '--display-driver', 'windows', '--rendering-method', 'gl_compatibility', '--path', str(PROJECT), '--script', 'res://test_audio_controls_peer.gd', '--', role, tmp, str(port)], stdout=logs[role], stderr=subprocess.STDOUT)

        def wait(*names):
            deadline = time.monotonic() + 60
            while time.monotonic() < deadline:
                for role, process in processes.items():
                    if process.poll() is not None:
                        raise RuntimeError(f'{role} exited early: {process.returncode}')
                if all((directory / name).exists() for name in names):
                    return
                time.sleep(.05)
            raise TimeoutError(str(names))

        try:
            launch('host')
            wait('host_ready')
            launch('a')
            wait('host_one', 'a_connected', 'host_high', 'host_low', 'host_roll', 'a_audio_checked')
            (directory / 'finish').touch()
            for role, proc in processes.items():
                if proc.wait(timeout=15):
                    raise RuntimeError(f'{role} failed')
            for role, handle in logs.items():
                handle.flush()
                text = (directory / (role + '.log')).read_text(encoding='utf-8', errors='replace')
                print(f'--- {role} ---\n{text}')
                if 'ERROR:' in text or 'SCRIPT ERROR:' in text:
                    raise RuntimeError(f'{role} logged errors')
            print('AUDIO CONTROLS NETWORK PASS')
        finally:
            for proc in processes.values():
                if proc.poll() is None:
                    proc.terminate()
                    proc.wait(timeout=10)
            for handle in logs.values():
                handle.close()
            if sys.exc_info()[0] is not None:
                for role in logs:
                    print(f'--- {role} ---\n' + (directory / (role + '.log')).read_text(encoding='utf-8', errors='replace'))


if __name__ == '__main__':
    main()
