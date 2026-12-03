"""Run a localhost-only stdlib download server without a console window."""
import runpy
import sys
from pathlib import Path

sys.stderr = Path(__file__).with_name("server.log").open("a", buffering=1)
runpy.run_module("http.server", run_name="__main__")
