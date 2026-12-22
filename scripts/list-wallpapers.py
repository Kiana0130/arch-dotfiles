#!/usr/bin/env python3
"""
Lightweight on-demand wallpaper directory scanner for Quickshell Wallpapers utility (Phase 5).

- Does NOT run a background daemon.
- Does NOT start hyprpaper, awww, or swww.
- Checks for Phase 6 integration hook (scripts/set-wallpaper.sh) and reports single available backend honestly.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
from pathlib import Path

IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".avif"}
MAX_WALLPAPERS = 120


def resolve_wallpaper_dir(explicit_dir: Path | None) -> Path:
    if explicit_dir is not None:
        return explicit_dir.expanduser()

    home = Path.home()
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or (home / ".config"))
    cfg_file = config_home / "arch-dotfiles" / "wallpapers.json"
    if cfg_file.is_file():
        try:
            data = json.loads(cfg_file.read_text(encoding="utf-8"))
            if isinstance(data, dict) and isinstance(data.get("directory"), str) and data["directory"].strip():
                return Path(data["directory"].strip()).expanduser()
        except Exception:
            pass

    for candidate in (
        home / "Pictures" / "Wallpapers",
        home / "Pictures" / "wallpapers",
        home / "Pictures",
    ):
        if candidate.is_dir():
            return candidate
    return home / "Pictures" / "Wallpapers"


def detect_single_backend() -> str:
    # Single wallpaper backend for arch-dotfiles: awww 0.12.1
    if shutil.which("awww"):
        return "awww"
    if shutil.which("hyprpaper"):
        return "hyprpaper"
    return "none"


def read_selected_state() -> tuple[str, dict[str, str]]:
    home = Path.home()
    state_home = Path(os.environ.get("XDG_STATE_HOME") or (home / ".local" / "state"))
    sel_file = state_home / "arch-dotfiles" / "selected-wallpaper.json"
    if not sel_file.is_file():
        return "", {}
    try:
        data = json.loads(sel_file.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            path = data["path"] if isinstance(data.get("path"), str) else ""
            monitors: dict[str, str] = {}
            if isinstance(data.get("monitors"), dict):
                for k, v in data["monitors"].items():
                    if isinstance(k, str) and isinstance(v, str) and k.strip() and v.strip():
                        monitors[k.strip()] = v.strip()
            return path, monitors
    except Exception:
        pass
    return "", {}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="List wallpapers from configured directory.")
    parser.add_argument("--dir", type=Path, default=None, help="Override wallpaper directory")
    args = parser.parse_args(argv)

    script_dir = Path(__file__).resolve().parent
    repo_root = script_dir.parent
    phase6_script = script_dir / "set-wallpaper.sh"
    bundled_dir = repo_root / "quickshell" / "assets" / "cozy-retro"
    wp_dir = resolve_wallpaper_dir(args.dir)

    items: list[dict[str, object]] = []
    seen_realpaths: set[str] = set()

    def scan_dir(target_dir: Path, source_kind: str) -> list[dict[str, object]]:
        found: list[dict[str, object]] = []
        if not target_dir.is_dir():
            return found
        entries: list[tuple[float, Path, int]] = []
        try:
            for entry in os.scandir(target_dir):
                if not entry.is_file(follow_symlinks=True):
                    continue
                p = Path(entry.path)
                if p.suffix.lower() not in IMAGE_EXTS:
                    continue
                try:
                    st = entry.stat()
                    entries.append((st.st_mtime, p, st.st_size))
                except OSError:
                    continue
        except OSError:
            pass

        entries.sort(key=lambda t: t[0], reverse=True)
        for _mtime, path_obj, size_bytes in entries:
            try:
                real = str(path_obj.resolve())
            except OSError:
                real = str(path_obj)
            if real in seen_realpaths:
                continue
            seen_realpaths.add(real)
            found.append({
                "name": path_obj.name,
                "path": real,
                "sizeBytes": size_bytes,
                "source": source_kind,
            })
        return found

    # Include bundled Cozy Retro Planner wallpapers first, then user directory wallpapers
    items.extend(scan_dir(bundled_dir, "bundled"))
    items.extend(scan_dir(wp_dir, "user"))
    items = items[:MAX_WALLPAPERS]

    selected_path, monitor_assignments = read_selected_state()

    payload = {
        "directory": str(wp_dir),
        "bundledDirectory": str(bundled_dir),
        "exists": wp_dir.is_dir() or bundled_dir.is_dir(),
        "phase6ScriptReady": phase6_script.is_file() and os.access(phase6_script, os.X_OK),
        "phase6ScriptPath": str(phase6_script),
        "detectedBackend": detect_single_backend(),
        "selectedPath": selected_path,
        "monitorAssignments": monitor_assignments,
        "wallpapers": items,
    }
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
