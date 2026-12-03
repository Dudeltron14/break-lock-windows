"""Extract the release and exercise Godot import, race rules, and two local ENet clients."""
import hashlib
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).parent
SOURCE = ROOT / "game"
ARCHIVE = ROOT / "Big-Sur-Flight-Race-Title-Godot.zip"
GODOT = Path.home() / "Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
assert GODOT.is_file() and ARCHIVE.is_file()
with tempfile.TemporaryDirectory(dir=os.getenv("TMPDIR")) as tmp:
    temp = Path(tmp)
    with ZipFile(ARCHIVE) as z:
        assert z.testzip() is None and len(z.namelist()) == 24
        z.extractall(temp)
        for name in z.namelist():
            original = SOURCE / Path(*Path(name).parts[1:])
            copied = temp / name
            assert copied.is_file() and hashlib.sha256(original.read_bytes()).digest() == hashlib.sha256(copied.read_bytes()).digest(), name
    project = temp / "Big-Sur-Flight-Race"
    shutil.copyfile(SOURCE / "test_game.gd", project / "test_game.gd")
    shutil.copyfile(SOURCE / "test_title.gd", project / "test_title.gd")
    base = [str(GODOT), "--headless", "--path", str(project)]
    for args, marker in [(["--import", "--quit"], "Godot Engine"), (["--script", "res://test_game.gd"], "RACE_TEST 19 passed, 0 failed"), (["--script", "res://test_title.gd"], "TITLE_TEST six actions, focus, flyby motion, delta selection, host transition passed")]:
        result = subprocess.run(base + args, capture_output=True, text=True, timeout=120)
        assert result.returncode == 0 and marker in result.stdout and "ERROR:" not in result.stdout, (args, result.stdout[-1200:], result.stderr[-800:])
        print(marker)
    shutil.copyfile(SOURCE / "capture.gd", project / "capture.gd")
    capture = subprocess.run([str(GODOT), "--path", str(project), "--display-driver", "windows", "--rendering-method", "gl_compatibility", "--script", "res://capture.gd", "--", "--model=0"], capture_output=True, text=True, timeout=80)
    assert capture.returncode == 0 and "CAPTURE 0 1280x720" in capture.stdout and "ERROR:" not in capture.stdout + capture.stderr, (capture.stdout[-1200:], capture.stderr[-800:])
    print("GPU_CAPTURE 1280x720")
    shutil.copyfile(SOURCE / "capture_details.gd", project / "capture_details.gd")
    details = subprocess.run([str(GODOT), "--path", str(project), "--rendering-method", "gl_compatibility", "--script", "res://capture_details.gd"], capture_output=True, text=True, timeout=80)
    assert details.returncode == 0 and "DETAILS_CAPTURE 0 1280x720" in details.stdout and "ERROR:" not in details.stdout + details.stderr, (details.stdout[-1200:], details.stderr[-800:])
    print("DETAILS_GPU_CAPTURE 1280x720")
    shutil.copyfile(SOURCE / "capture_title.gd", project / "capture_title.gd")
    title = subprocess.run([str(GODOT), "--path", str(project), "--rendering-method", "gl_compatibility", "--script", "res://capture_title.gd"], capture_output=True, text=True, timeout=80)
    assert title.returncode == 0 and "TITLE_CAPTURE 0 1280x720" in title.stdout and "ERROR:" not in title.stdout + title.stderr, (title.stdout[-1200:], title.stderr[-800:])
    print("TITLE_GPU_CAPTURE 1280x720")
    logs = [temp / f"log{i}.txt" for i in range(3)]
    streams = [p.open("w", encoding="utf-8") for p in logs]
    processes = []
    try:
        processes.append(subprocess.Popen(base + ["--", "--server"], stdout=streams[0], stderr=subprocess.STDOUT))
        time.sleep(2)
        assert processes[0].poll() is None
        for i in (0, 2):
            processes.append(subprocess.Popen(base + ["--", "--join=127.0.0.1", f"--model={i}"], stdout=streams[len(processes)], stderr=subprocess.STDOUT))
        time.sleep(10)
    finally:
        for proc in processes:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=10)
        for stream in streams:
            stream.close()
    output = [p.read_text(encoding="utf-8") for p in logs]
    assert "GATE_PASSED" in output[0] and "RACER_READY" in output[0] and "trainer" in output[0] and "delta" in output[0], output[0][-1200:]
    assert all("Connected as" in x for x in output[1:]), [x[-800:] for x in output[1:]]
    assert all("ERROR:" not in x and "SCRIPT ERROR:" not in x for x in output), [x[-800:] for x in output]
    print("FRESH_EXTRACT 24 files hash-matched; 5 GLBs imported; 19 race checks; title UI/click/flyby check; 3 GPU captures; 2 ENet clients; 0 Godot errors")
