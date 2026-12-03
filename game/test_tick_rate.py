"""Sample real server physics, snapshot RPC calls and client receipts on loopback."""
import os
import subprocess
import tempfile
import time
from pathlib import Path

project = Path(__file__).resolve().parent
godot = os.environ.get("GODOT", str(Path.home() / "Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64.exe"))
base = [godot, "--headless", "--path", str(project), "--script", "res://test_tick_rate.gd", "--"]
for mode in ("dedicated", "host"):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "server.log"
        with path.open("w", encoding="utf-8") as log:
            args = ["--server", "--port=7391"] if mode == "dedicated" else ["--sample-host"]
            server = subprocess.Popen(base + args, stdout=log, stderr=subprocess.STDOUT)
            try:
                marker = "Dedicated race server" if mode == "dedicated" else "Hosting on UDP"
                deadline = time.monotonic() + 60
                while marker not in path.read_text(encoding="utf-8", errors="replace"):
                    if server.poll() is not None or time.monotonic() >= deadline:
                        raise AssertionError("server failed to start: " + path.read_text(encoding="utf-8", errors="replace"))
                    time.sleep(0.1)
                client = subprocess.run(base, capture_output=True, text=True, timeout=60)
                output = client.stdout + client.stderr
                assert client.returncode == 0 and "TICK_SAMPLE" in output and "ERROR:" not in output, output
                server.wait(timeout=15)
                server_output = path.read_text(encoding="utf-8", errors="replace")
                assert server.returncode == 0 and "TICK_SAMPLE" in server_output and "ERROR:" not in server_output, server_output
                print(mode, server_output[server_output.index("TICK_SAMPLE"):].splitlines()[0])
                print(mode, output[output.index("TICK_SAMPLE"):].splitlines()[0])
            finally:
                if server.poll() is None:
                    server.terminate()
                    server.wait(timeout=8)
