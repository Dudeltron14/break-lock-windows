# Skyline Rally automatic Windows publishing

The `Skyline Rally Publisher` Windows scheduled task checks the local repository's current `HEAD` every minute. When it differs from the published commit, `publish_scheduled.py` runs `publish_snapshot.py` against an isolated snapshot of that commit. Uncommitted files are not included. Commits made in other clones must first be fetched and checked out here; the task does not pull or merge them.

The publisher imports and exports the game, tests the ZIP, runs the extracted executable, and verifies the public download's SHA-256 before replacing the page. For distribution, it strips embedded photographic city textures from isolated export copies; gameplay uses the stylized materials and original captures remain untouched in the source checkout. The original-photography fallback is therefore not included in published builds. A lock prevents overlapping builds; if HEAD changes while building, the old build is discarded. A failed build leaves the previous release in place. The complete Godot template and tool paths are configured in the publisher scripts.

The PC, existing `Skyline Rally Downloads` task, Cloudflare tunnel, and publisher task must be running for automatic publishing and public downloads to work. The publisher log is `.git/skyline-publish.log`, outside the download directory. Check Task Scheduler's `Skyline Rally Publisher` task and the log if a commit is not published. Full city imports can take several minutes.

A local Git `post-commit` hook starts Forgejo sync in the background when a commit is made on `main`. Rapid commits queue behind the existing sync lock; the worker pushes the latest `main` through a private SSH tunnel to the Godot VM and never force-pushes. If the VM or network is unavailable, the failure is logged; the next commit triggers another attempt. To retry without another commit, run `C:\Python314\pythonw.exe .git\forgejo_sync.py`. The disabled `Skyline Rally Forgejo Sync` task is retained as a rollback; it does not poll. Sync uses the Windows Credential Manager entry for `lfs.dudeltron14.win`. Check `.git/forgejo-sync.log` for results. This hook is local to this checkout and uncommitted changes are not synced.

Manual publisher run from this directory: `python publish_scheduled.py`.

## Automatic Forgejo Releases

After each verified Windows build is published to `release/`, `publish_scheduled.py` also calls `publish_forgejo_release.py` to publish the ZIP as a tagged Forgejo Release (`build-<short7>`) on `https://lfs.dudeltron14.win/Dudeltron14/urban-air-superiority/releases` (once the commit is pushed to `origin/main`), and automatically deletes older `build-*` releases and tags so only the newest automated build stays on Forgejo. It reuses your existing Windows Credential Manager login for `lfs.dudeltron14.win`, is idempotent (skipping commits already released with a matching asset), and can also be triggered manually via `python publish_forgejo_release.py`.
