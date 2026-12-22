#!/usr/bin/env python3
"""
On-demand Screen Time daily/weekly history reader for arch-dotfiles (Stage 5).

- Reads existing daily rotated JSON files written by ScreenTimeService in:
    ${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/screen-time/YYYY-MM-DD.json
- Strictly read-only, one-shot (no daemon, no polling).
- Respects privacy policy: reads ONLY appClass keys & integer durations.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import sys
from pathlib import Path

WEEKDAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]


def read_day(st_dir: Path, date_key: str) -> tuple[int, dict[str, int]]:
    path = st_dir / f"{date_key}.json"
    if not path.is_file():
        return 0, {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(data, dict) or not isinstance(data.get("apps"), dict):
            return 0, {}
        apps: dict[str, int] = {}
        total = 0
        for cls, raw_val in data["apps"].items():
            if not isinstance(cls, str) or not cls.strip():
                continue
            try:
                sec = int(round(float(raw_val)))
            except (TypeError, ValueError):
                continue
            if sec > 0:
                apps[cls.strip()] = sec
                total += sec
        return total, apps
    except Exception:
        return 0, {}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Read 7-day Screen Time analytics window.")
    parser.add_argument("--date", type=str, default="", help="Selected end date YYYY-MM-DD (default: today)")
    parser.add_argument("--days", type=int, default=7, help="Number of days in window (default: 7)")
    args = parser.parse_args(argv)

    today = dt.date.today()
    if args.date:
        try:
            selected = dt.date.fromisoformat(args.date)
        except ValueError:
            selected = today
    else:
        selected = today

    days = max(1, min(14, args.days))
    data_home = Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local" / "share"))
    st_dir = data_home / "arch-dotfiles" / "screen-time"

    weekly = []
    for offset in range(days - 1, -1, -1):
        d = selected - dt.timedelta(days=offset)
        dk = d.isoformat()
        total, _ = read_day(st_dir, dk)
        weekly.append({
            "date": dk,
            "dayLabel": WEEKDAYS[d.weekday()],
            "dayNum": d.day,
            "totalSeconds": total,
            "isSelected": d == selected,
            "isToday": d == today,
        })

    sel_key = selected.isoformat()
    prev_key = (selected - dt.timedelta(days=1)).isoformat()
    sel_total, sel_apps_map = read_day(st_dir, sel_key)
    prev_total, _ = read_day(st_dir, prev_key)

    entries = [
        {
            "appClass": k,
            "seconds": v,
            "ratio": (v / sel_total) if sel_total > 0 else 0.0,
        }
        for k, v in sorted(sel_apps_map.items(), key=lambda kv: kv[1], reverse=True)
    ]

    payload = {
        "selectedDate": sel_key,
        "todayDate": today.isoformat(),
        "selectedTotalSeconds": sel_total,
        "prevDayTotalSeconds": prev_total,
        "deltaVsPrevSeconds": sel_total - prev_total,
        "entries": entries,
        "weekly": weekly,
    }
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
