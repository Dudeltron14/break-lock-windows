# Break Lock — GitHub-Backed Dedicated Room Server (Docker + Watchtower)

Lightweight x86_64 Docker stack (<500 MB disk total) that:
- Spawns per-room headless Godot WebSocket servers behind 5-character Room Codes (`POST /api/rooms`, `wss://<domain>/ws/<CODE>`)
- Redirects browser visits (`/`) to `https://github.com/Dudeltron14/break-lock-windows/releases/latest`
- Auto-updates both the **Docker image** (from GHCR `ghcr.io/dudeltron14/break-lock-windows:latest` via Watchtower) and the **Godot server pack** (`BreakLock-Server-*.pck` from GitHub Releases tag `server-latest`)

## One-Time Switch on Your Docker Host
Update your `docker-compose.yml` to use `ghcr.io/dudeltron14/break-lock-windows:latest` (from this folder) and pull once:
```bash
docker compose pull && docker compose up -d
```

From then on:
- Pushing changes in `docker/**` to `main` automatically builds & pushes `ghcr.io/dudeltron14/break-lock-windows:latest` via GitHub Actions, and Watchtower restarts the container within 2 minutes.
- Pushing changes in `game/**` to `main` automatically exports `BreakLock-Server-<sha>.pck` on GitHub Actions, publishes it to the `server-latest` release, and triggers an instant update (plus a 5-minute fallback poll).
