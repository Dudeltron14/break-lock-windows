"""Fetch and summarize recent Break Lock client debug logs from play.dudeltron14.win.

Reads UPDATE_SECRET from `break-lock-windows/.env.local` (gitignored) or environment variable.
Usage:
    python tools/fetch_playtest_logs.py [--limit 10] [--raw <filename>]
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

BASE_URL = os.environ.get("GAME_SERVER_URL", "https://play.dudeltron14.win").rstrip("/")
ENV_FILE = Path(__file__).resolve().parent.parent / ".env.local"


def load_secret() -> str:
    sec = os.environ.get("UPDATE_SECRET", "").strip()
    if sec:
        return sec
    if ENV_FILE.is_file():
        for line in ENV_FILE.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("UPDATE_SECRET="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    return ""


def api_get(path: str, secret: str) -> bytes:
    headers = {"User-Agent": "BreakLock-LogReview/1.0"}
    if secret:
        headers["Authorization"] = f"Bearer {secret}"
    req = urllib.request.Request(f"{BASE_URL}{path}", headers=headers)
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.read()


def summarize_log(name: str, text: str) -> str:
    lines = text.splitlines()
    meta = {}
    for ln in lines[:12]:
        if ":" in ln and not ln.startswith("==="):
            k, v = ln.split(":", 1)
            meta[k.strip()] = v.strip()
    boot = [ln for ln in lines if "[BOOT]" in ln]
    hitches = [ln for ln in lines if "[HITCH]" in ln]
    errors = [ln for ln in lines if re.search(r"\b(ERROR|SCRIPT ERROR|Crash|Assertion)\b", ln)]
    warns = [ln for ln in lines if "WARNING:" in ln]

    worst_hitch = 0.0
    for h in hitches:
        m = re.search(r"frame=([0-9.]+)ms", h)
        if m:
            worst_hitch = max(worst_hitch, float(m.group(1)))

    out = [
        f"--- {name} ---",
        f"  Callsign: {meta.get('Callsign', '?')} | Ver: {meta.get('Version', '?')} | Room: {meta.get('Room', '?')} | Reason: {meta.get('Reason', '?')} | GPU: {meta.get('GPU', '?')}",
    ]
    if boot:
        out.append(f"  Boot: {boot[-1]}")
    out.append(
        f"  Counts: errors={len(errors)} warnings={len(warns)} hitches={len(hitches)}"
        + (f" (worst={worst_hitch:.1f}ms)" if hitches else "")
    )
    if errors:
        out.append("  Sample Errors:")
        for e in errors[:8]:
            out.append(f"    {e[:180]}")
    if hitches:
        out.append("  Sample Hitches:")
        for h in hitches[:5]:
            out.append(f"    {h[:180]}")
    return "\n".join(out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=10, help="Number of newest logs to summarize")
    ap.add_argument("--raw", type=str, default="", help="Print full raw contents of a specific log file")
    args = ap.parse_args()

    secret = load_secret()
    if not secret:
        print(f"Missing UPDATE_SECRET. Put `UPDATE_SECRET=<your-secret>` in:\n  {ENV_FILE}", file=sys.stderr)
        return 2

    if args.raw:
        print(api_get(f"/api/admin/logs/{args.raw}", secret).decode("utf-8", errors="replace"))
        return 0

    listing = json.loads(api_get("/api/admin/logs", secret).decode("utf-8"))
    logs = listing.get("logs", [])
    print(f"Total collected client logs on {BASE_URL}: {len(logs)}")
    for item in logs[: args.limit]:
        fname = item["file"]
        body = api_get(f"/api/admin/logs/{fname}", secret).decode("utf-8", errors="replace")
        print(summarize_log(fname, body))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
