"""Local ENet smoke: dedicated server plus two distinct aircraft clients."""
import subprocess
import os
import sys
import tempfile
import time
from pathlib import Path

GODOT = Path.home() / "Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64.exe"
PROJECT = Path(__file__).parent
BASE = [str(GODOT), "--headless", "--path", str(PROJECT)]
CITY_MAP = os.environ.get("CITY_TEST_MAP", "big_sur")
assert CITY_MAP in ("big_sur", "new_york", "tokyo", "chicago")
def wait_for(log, markers, processes, timeout=240):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        output = log.read_text(encoding="utf-8")
        if all(marker in output for marker in markers):
            return
        if any(p.poll() is not None for p in processes):
            raise AssertionError("peer exited: " + output[-3000:])
        time.sleep(0.5)
    raise AssertionError("timed out waiting for " + repr(markers) + ": " + output[-3000:])

# Launch the real engine, not the console shim: terminate/wait must own the process holding the logs.
invalid = subprocess.run(BASE + ["--quit-after", "2", "--", "--server", "--map=not_a_map"], capture_output=True, text=True, timeout=20)
invalid_output = invalid.stdout + invalid.stderr
assert invalid.returncode == 1 and "Unknown map: not_a_map" in invalid_output and "Dedicated race server" not in invalid_output, invalid_output

with tempfile.TemporaryDirectory() as tmp:
    logs = [Path(tmp) / f"peer{i}.log" for i in range(3)]
    handles = [p.open("w", encoding="utf-8") for p in logs]
    clients = []
    server = None
    try:
        server = subprocess.Popen(BASE + ["--", "--server", f"--map={CITY_MAP}"], stdout=handles[0], stderr=subprocess.STDOUT)
        wait_for(logs[0], ["Dedicated race server"], [server])
        for i in (0, 2):
            pilot = ["--script", "res://test_network_pilot.gd"] if i == 0 else []
            clients.append(subprocess.Popen(BASE + pilot + ["--", "--join=127.0.0.1", f"--model={i}"], stdout=handles[len(clients) + 1], stderr=subprocess.STDOUT))
        wait_for(logs[0], ["trainer", "delta", "GATE_PASSED"], [server, *clients])
        for log in logs[1:]:
            wait_for(log, ["COURSE_RECEIVED 5", "SKY_SYNC ", f"MAP_RECEIVED {CITY_MAP}"], [server, *clients])
    finally:
        failed = sys.exc_info()[0] is not None
        for proc in [*clients, server]:
            if proc and proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=8)
        for f in handles:
            f.close()
        if failed:
            for log in logs:
                print(f"\n--- {log.name} ---\n{log.read_text(encoding='utf-8', errors='replace')}", file=sys.stderr)
    server_output = logs[0].read_text(encoding="utf-8")
    assert "RACER_READY" in server_output and "trainer" in server_output and "delta" in server_output, server_output[:1500]
    assert "GATE_PASSED" in server_output, "autopilot did not reach first gate: " + server_output[:1500]
    assert "ERROR:" not in server_output and "SCRIPT ERROR:" not in server_output, server_output[:1500]
    for i, log in zip((0, 2), logs[1:]):
        output = log.read_text(encoding="utf-8")
        assert "Connected as" in output, (i, output[:1500])
        assert "COURSE_RECEIVED 5" in output, (i, output[:1500])
        assert "SKY_SYNC " in output, (i, output[:1500])
        assert f"MAP_RECEIVED {CITY_MAP}" in output, (i, output[:1500])
        assert "ERROR:" not in output and "SCRIPT ERROR:" not in output, (i, output[:1500])
    print("NETWORK_TEST 2 clients received authoritative course and sky phase, 0 Godot errors")

with tempfile.TemporaryDirectory() as tmp:
    logs = [Path(tmp) / f"gui{i}.log" for i in range(3)]
    handles = [p.open("w", encoding="utf-8") for p in logs]
    processes = []
    try:
        command = BASE + ["--script", "res://test_gui_network.gd", "--"]
        gui_ip = os.environ.get("GUI_TEST_IP", "127.0.0.1")
        processes.append(subprocess.Popen(command + ["--gui-host", f"--gui-ip={gui_ip}", f"--city={CITY_MAP}"], stdout=handles[0], stderr=subprocess.STDOUT))
        wait_for(logs[0], ["GUI_HOST_READY"], processes)
        for index, choice in enumerate((0, 2), start=1):
            processes.append(subprocess.Popen(command + [f"--gui-ip={gui_ip}"] + (["--delta"] if choice == 2 else []), stdout=handles[index], stderr=subprocess.STDOUT))
        wait_for(logs[0], ["GUI_HOST_BOTH clients=2"], processes)
        for log in logs[1:]:
            wait_for(log, ["GUI_CLIENT_READY", f"MAP_RECEIVED {CITY_MAP}"], processes)
    finally:
        failed = sys.exc_info()[0] is not None
        for process in processes:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=8)
        for handle in handles:
            handle.close()
        if failed:
            for log in logs:
                print(f"\n--- {log.name} ---\n{log.read_text(encoding='utf-8', errors='replace')}", file=sys.stderr)
    output = [p.read_text(encoding="utf-8") for p in logs]
    assert "GUI_HOST_BOTH clients=2" in output[0], output[0][:2000]
    assert "RACER_READY" in output[0] and "trainer" in output[0] and "delta" in output[0], output[0][:2000]
    for log in output[1:]:
        assert "GUI_CLIENT_READY" in log and "COURSE_RECEIVED 5" in log and "SKY_SYNC " in log, log[:2000]
        assert f"MAP_RECEIVED {CITY_MAP}" in log, log[:2000]
    assert all("ERROR:" not in log and "SCRIPT ERROR:" not in log for log in output), [log[:1200] for log in output]
    print("GUI_NETWORK_TEST host and two clients used map, aircraft, address and UDP port controls; 0 Godot errors")
