"""Run the Skyline publisher unattended; logs stay outside the download directory."""
import sys
import traceback
from datetime import datetime
from pathlib import Path

import publish_forgejo_release
import publish_snapshot

if __name__ == '__main__':
    repo_dir = Path(__file__).resolve().parent
    log_path = repo_dir / '.git' / 'skyline-publish.log'
    with log_path.open('a', encoding='utf-8', buffering=1) as log:
        sys.stdout = sys.stderr = log
        print('\n---', datetime.now().isoformat(timespec='seconds'), '---')
        # Non-console exe: the scheduled task runs under pythonw every minute, and the _console.exe binary flashes a terminal window on each run.
        sys.argv = [sys.argv[0], '--godot', str(Path.home() / 'Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64.exe')]
        try:
            publish_snapshot.main()
        except Exception:
            traceback.print_exc()
            sys.exit(1)
        try:
            publish_forgejo_release.sync_latest_release(repo_dir)
        except Exception:
            traceback.print_exc()
