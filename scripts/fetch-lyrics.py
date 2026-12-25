#!/usr/bin/env python3
"""
Lightweight on-demand synced/plain lyrics fetcher & local cache for arch-dotfiles.

- Uses free, zero-API-key LRCLIB public API (https://lrclib.net) over stdlib urllib.
- Cleans noisy browser/YouTube MPRIS titles like "Artist - Song (Lyrics)" automatically.
- Caches results atomically in ${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/lyrics/
  so repeated plays load instantaneously and work offline.
- Zero background daemon or polling.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

LRC_LINE_RE = re.compile(r"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]")
NOISE_BRACKETS_RE = re.compile(
    r"\s*[\(\[\{][^)\]\}]*(?:official|lyric|video|audio|mv|hd|4k|remaster|visuali[sz]er|live|sped up|slowed|topic|vevo|feat\.?|ft\.?|from\s+the)[^)\]\}]*[\)\]\}]",
    re.IGNORECASE,
)
FEAT_TAIL_RE = re.compile(r"\s+(?:feat\.?|ft\.?|featuring)\s+.*$", re.IGNORECASE)
GENERIC_ARTISTS = {
    "", "unknown", "unknown artist", "youtube", "youtube music", "brave",
    "chromium", "firefox", "vibe music", "lyrics", "music", "vevo",
}


def cache_dir() -> Path:
    cache_home = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
    d = cache_home / "arch-dotfiles" / "lyrics"
    d.mkdir(parents=True, exist_ok=True)
    return d


def clean_track_metadata(raw_title: str, raw_artist: str) -> tuple[str, str]:
    title = (raw_title or "").strip()
    artist = (raw_artist or "").strip()

    # Strip trailing " - Topic" / "VEVO" suffixes from YouTube channels
    artist = re.sub(r"\s*-\s*Topic$", "", artist, flags=re.IGNORECASE).strip()

    # Clean noisy brackets from title
    title = NOISE_BRACKETS_RE.sub("", title).strip()
    # Strip trailing "| ..." or "// ..."
    title = re.split(r"\s+[\|•/]{1,2}\s+", title, maxsplit=1)[0].strip()

    # If title contains "Artist - Song" (common on YouTube/Brave MPRIS)
    if " - " in title:
        left, right = title.split(" - ", 1)
        left_clean = left.strip()
        right_clean = right.strip()
        artist_lower = artist.lower()
        looks_generic = (
            artist_lower in GENERIC_ARTISTS
            or artist_lower.endswith("vevo")
            or "music" in artist_lower
            or "lyrics" in artist_lower
            or left_clean.lower() == artist_lower
        )
        if left_clean and right_clean and (looks_generic or not artist):
            artist = left_clean
            title = right_clean

    title = FEAT_TAIL_RE.sub("", title).strip(" -–—")
    artist = FEAT_TAIL_RE.sub("", artist).strip(" -–—")
    return title, artist


def parse_lrc(lrc_text: str) -> list[dict[str, object]]:
    lines: list[dict[str, object]] = []
    for raw in (lrc_text or "").splitlines():
        matches = list(LRC_LINE_RE.finditer(raw))
        if not matches:
            continue
        lyric_text = LRC_LINE_RE.sub("", raw).strip()
        for m in matches:
            mins = int(m.group(1))
            secs = int(m.group(2))
            frac_str = m.group(3) or "0"
            if len(frac_str) == 1:
                frac = int(frac_str) / 10.0
            elif len(frac_str) == 2:
                frac = int(frac_str) / 100.0
            else:
                frac = int(frac_str[:3]) / 1000.0
            ts = round(mins * 60.0 + secs + frac, 2)
            lines.append({"time": ts, "text": lyric_text if lyric_text else "♪"})
    lines.sort(key=lambda item: float(item["time"]))
    return lines


def parse_plain(plain_text: str) -> list[dict[str, object]]:
    out: list[dict[str, object]] = []
    for raw in (plain_text or "").splitlines():
        txt = raw.strip()
        if txt:
            out.append({"time": -1.0, "text": txt})
    return out


def http_get_json(url: str) -> object | None:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "arch-dotfiles-quickshell/1.0 (https://github.com/arch-dotfiles)",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=6) as resp:
            if resp.status != 200:
                return None
            return json.loads(resp.read().decode("utf-8", errors="replace"))
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, OSError):
        return None


def record_to_payload(rec: dict, track: str, artist: str) -> dict[str, object] | None:
    if not isinstance(rec, dict):
        return None
    if rec.get("instrumental") is True:
        return {
            "found": True,
            "synced": False,
            "instrumental": True,
            "source": "lrclib",
            "track": str(rec.get("trackName") or track),
            "artist": str(rec.get("artistName") or artist),
            "message": "Instrumental track",
            "lines": [],
        }

    synced_raw = rec.get("syncedLyrics")
    if isinstance(synced_raw, str) and synced_raw.strip():
        parsed = parse_lrc(synced_raw)
        if parsed:
            return {
                "found": True,
                "synced": True,
                "instrumental": False,
                "source": "lrclib",
                "track": str(rec.get("trackName") or track),
                "artist": str(rec.get("artistName") or artist),
                "message": "",
                "lines": parsed,
            }

    plain_raw = rec.get("plainLyrics")
    if isinstance(plain_raw, str) and plain_raw.strip():
        parsed = parse_plain(plain_raw)
        if parsed:
            return {
                "found": True,
                "synced": False,
                "instrumental": False,
                "source": "lrclib",
                "track": str(rec.get("trackName") or track),
                "artist": str(rec.get("artistName") or artist),
                "message": "",
                "lines": parsed,
            }
    return None


def fetch_from_lrclib(track: str, artist: str, album: str, duration: int) -> dict[str, object] | None:
    # 1. Exact lookup via /api/get when both track & artist are known
    if track and artist:
        params: dict[str, str] = {"track_name": track, "artist_name": artist}
        if album:
            params["album_name"] = album
        if duration > 0:
            params["duration"] = str(duration)
        url = "https://lrclib.net/api/get?" + urllib.parse.urlencode(params)
        data = http_get_json(url)
        if isinstance(data, dict):
            payload = record_to_payload(data, track, artist)
            if payload:
                return payload

    # 2. Fallback fuzzy search via /api/search
    q = f"{artist} {track}".strip() if artist else track
    if not q:
        return None
    search_url = "https://lrclib.net/api/search?" + urllib.parse.urlencode({"q": q})
    results = http_get_json(search_url)
    if not isinstance(results, list) or not results:
        return None

    # Prefer synced match closest in duration, then plain lyrics
    best_synced = None
    best_synced_diff = 10**9
    best_plain = None

    for rec in results[:12]:
        if not isinstance(rec, dict):
            continue
        payload = record_to_payload(rec, track, artist)
        if not payload:
            continue
        if payload.get("synced"):
            rec_dur = int(rec.get("duration") or 0)
            diff = abs(rec_dur - duration) if (duration > 0 and rec_dur > 0) else 0
            if diff < best_synced_diff:
                best_synced_diff = diff
                best_synced = payload
        elif best_plain is None:
            best_plain = payload

    return best_synced or best_plain


def atomic_write_json(target: Path, payload: dict[str, object]) -> None:
    fd, tmp_name = tempfile.mkstemp(prefix=".lyrics-", suffix=".tmp", dir=str(target.parent))
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(payload, ensure_ascii=False) + "\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_path, target)
    except Exception:
        tmp_path.unlink(missing_ok=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fetch & cache synced lyrics for arch-dotfiles.")
    parser.add_argument("--title", default="")
    parser.add_argument("--artist", default="")
    parser.add_argument("--album", default="")
    parser.add_argument("--duration", type=int, default=0)
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args(argv)

    track, artist = clean_track_metadata(args.title, args.artist)
    if not track:
        sys.stdout.write(json.dumps({
            "found": False,
            "synced": False,
            "instrumental": False,
            "cached": False,
            "message": "No track playing",
            "lines": [],
        }) + "\n")
        return 0

    key_str = f"{artist.lower()}::{track.lower()}"
    cache_key = hashlib.sha256(key_str.encode("utf-8")).hexdigest()[:24]
    cfile = cache_dir() / f"{cache_key}.json"

    if not args.force and cfile.is_file():
        try:
            cached = json.loads(cfile.read_text(encoding="utf-8"))
            if isinstance(cached, dict) and cached.get("found") is True:
                cached["cached"] = True
                sys.stdout.write(json.dumps(cached, ensure_ascii=False) + "\n")
                return 0
        except Exception:
            pass

    fetched = fetch_from_lrclib(track, artist, (args.album or "").strip(), max(0, args.duration))
    if fetched is not None:
        fetched["cached"] = False
        atomic_write_json(cfile, fetched)
        sys.stdout.write(json.dumps(fetched, ensure_ascii=False) + "\n")
        return 0

    sys.stdout.write(json.dumps({
        "found": False,
        "synced": False,
        "instrumental": False,
        "cached": False,
        "track": track,
        "artist": artist,
        "message": f"No lyrics found for \"{track}\"",
        "lines": [],
    }, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
