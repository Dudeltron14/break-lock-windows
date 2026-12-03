"""Run real host + two client UI lifecycle test. Set GODOT_BIN to the engine executable."""
import os
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PROJECT = Path(__file__).resolve().parent
GODOT = os.environ.get("GODOT_BIN", str(Path.home() / "Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64.exe"))
TIMEOUT = 120


def main():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        processes, logs = {}, {}

        def wait(*markers):
            deadline = time.monotonic() + TIMEOUT
            while time.monotonic() < deadline:
                for role, process in processes.items():
                    if process.poll() is not None:
                        raise RuntimeError(f"{role} exited unexpectedly: {process.returncode}")
                if all((directory / marker).exists() for marker in markers):
                    print("PASS", ", ".join(markers), flush=True)
                    return
                time.sleep(0.1)
            raise TimeoutError(f"timed out waiting for {markers}")

        def signal(name):
            (directory / name).touch()

        def launch(role):
            logs[role] = (directory / f"{role}.log").open("w", encoding="utf-8")
            command = [GODOT, "--headless", "--path", str(PROJECT), "--script", "res://test_lifecycle_peer.gd", "--", role, str(directory), str(port)]
            processes[role] = subprocess.Popen(command, stdout=logs[role], stderr=subprocess.STDOUT)

        try:
            print(f"Testing UDP {port}", flush=True)
            launch("host")
            wait("host_ready")
            launch("a")
            launch("b")
            wait("host_both", "a_connected", "b_connected")
            signal("a_leave")
            wait("a_menu")
            signal("check_one")
            signal("b_check")
            wait("host_one", "b_still_connected")
            signal("a_rejoin")
            wait("a_rejoined")
            signal("check_rejoin")
            wait("host_rejoined")
            signal("await_shutdown")
            signal("host_leave")
            wait("host_menu", "a_shutdown", "b_shutdown")
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
                if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
                    probe.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
                probe.bind(("127.0.0.1", port))
            print(f"PASS UDP {port} released", flush=True)
            signal("rehost")
            wait("host_rehosted")
            signal("finish")
            for role, process in processes.items():
                code = process.wait(timeout=20)
                if code:
                    raise RuntimeError(f"{role} exited with {code}")
            for role, handle in logs.items():
                handle.flush()
                output = (directory / f"{role}.log").read_text(encoding="utf-8", errors="replace")
                if "ERROR:" in output or "SCRIPT ERROR:" in output:
                    raise RuntimeError(f"Godot error in {role} log")
            print("LIFECYCLE TEST PASSED", flush=True)
        finally:
            failed = sys.exc_info()[0] is not None
            for process in processes.values():
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=8)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
            for handle in logs.values():
                handle.close()
            if failed:
                for role in logs:
                    print(f"\n--- {role} ---\n{(directory / (role + '.log')).read_text(encoding='utf-8', errors='replace')}", file=sys.stderr)


if __name__ == "__main__":
    main()
