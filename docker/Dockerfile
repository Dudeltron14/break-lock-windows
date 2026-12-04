# syntax=docker/dockerfile:1
# Lean x86_64 small-server image: official Godot 4.7.1 Linux release runtime + async lobby/WS proxy.
# Zero Godot editor or project import on the server; pulls prebuilt BreakLock-Server-*.pck from GitHub Releases.
FROM python:3.12-slim

LABEL org.opencontainers.image.source="https://github.com/Dudeltron14/break-lock-windows"
LABEL org.opencontainers.image.description="Break Lock Linux Dedicated Room Server & Lobby Proxy"

ARG GODOT_TEMPLATES_URL=https://github.com/godotengine/godot/releases/download/4.7.1-stable/Godot_v4.7.1-stable_export_templates.tpz

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl unzip libfontconfig1 libstdc++6 \
      libx11-6 libxcursor1 libxinerama1 libxi6 libxrandr2 libdbus-1-3 libxkbcommon0 libgl1 \
    && rm -rf /var/lib/apt/lists/* \
    && pip install --no-cache-dir aiohttp==3.11.11

# Fetch ONLY templates/linux_release.x86_64 (~45 MB) via HTTP range requests instead of the full 1.28 GB archive
RUN GODOT_TEMPLATES_URL="${GODOT_TEMPLATES_URL}" python - <<'PY'
import io, os, urllib.request, zipfile

url = os.environ['GODOT_TEMPLATES_URL']

class RZ(io.RawIOBase):
    def __init__(self, u):
        self.p = 0
        with urllib.request.urlopen(urllib.request.Request(u, method='HEAD'), timeout=30) as r:
            self.u, self.s = r.geturl(), int(r.headers['Content-Length'])
    def readable(self): return True
    def seekable(self): return True
    def tell(self): return self.p
    def seek(self, o, w=0):
        self.p = o if w == 0 else (self.p + o if w == 1 else self.s + o)
        return self.p
    def read(self, n=-1):
        if self.p >= self.s:
            return b''
        e = self.s - 1 if n < 0 else min(self.s - 1, self.p + n - 1)
        req = urllib.request.Request(self.u, headers={'Range': f'bytes={self.p}-{e}'})
        with urllib.request.urlopen(req, timeout=120) as r:
            d = r.read()
        self.p += len(d)
        return d

with zipfile.ZipFile(RZ(url)) as zf:
    with open('/usr/local/bin/godot-headless', 'wb') as out:
        out.write(zf.read('templates/linux_release.x86_64'))
PY
RUN chmod +x /usr/local/bin/godot-headless

WORKDIR /app
COPY lobby_server.py /app/lobby_server.py

ENV HOME=/tmp \
    DATA_DIR=/data \
    PORT=8080 \
    MAX_ROOMS=4 \
    ROOM_IDLE_SECONDS=180 \
    POLL_INTERVAL_SECONDS=300 \
    GITHUB_REPO=Dudeltron14/break-lock-windows \
    GITHUB_SERVER_TAG=server-latest \
    GODOT_BIN=/usr/local/bin/godot-headless

VOLUME ["/data"]
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8080/health || exit 1

CMD ["python", "/app/lobby_server.py"]
