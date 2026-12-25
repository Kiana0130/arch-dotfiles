#!/usr/bin/env python3
"""
Lightweight on-demand clipboard history helper for arch-dotfiles (Quickshell).

- Wraps `cliphist` + `wl-copy` with zero background daemon or polling inside QML.
- Never prints or logs clipboard contents to stderr/files.
- Image previews are decoded strictly on demand into an ephemeral runtime dir.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

BINARY_RE = re.compile(r"^\[\[\s*binary data\s+(.+?)\s*\]\]$", re.IGNORECASE)
MAX_PREVIEW_LEN = 180


def runtime_preview_dir() -> Path:
    rt = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    d = Path(rt) / "arch-dotfiles-clip-preview"
    d.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(d, 0o700)
    except OSError:
        pass
    return d


def cleanup_previews() -> None:
    rt = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    d = Path(rt) / "arch-dotfiles-clip-preview"
    if d.is_dir():
        for child in d.iterdir():
            try:
                child.unlink()
            except OSError:
                pass


def ensure_watchers_running() -> None:
    """Start cliphist text/image wl-paste watchers once if Wayland is active and none are running."""
    if not os.environ.get("WAYLAND_DISPLAY"):
        return
    if not shutil.which("cliphist") or not shutil.which("wl-paste"):
        return

    # Check existing wl-paste watchers cleanly without self-matching shell commands
    check = subprocess.run(["pgrep", "-x", "wl-paste"], capture_output=True)
    if check.returncode == 0:
        return

    has_systemd_run = bool(shutil.which("systemd-run"))
    watchers = (
        ("arch-dotfiles-cliphist-text", ["wl-paste", "--type", "text", "--watch", "cliphist", "store"]),
        ("arch-dotfiles-cliphist-image", ["wl-paste", "--type", "image", "--watch", "cliphist", "store"]),
    )
    for unit_name, cmd in watchers:
        try:
            if has_systemd_run:
                subprocess.run(
                    ["systemd-run", "--user", "--collect", "--quiet", f"--unit={unit_name}", *cmd],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=3,
                )
            else:
                subprocess.Popen(
                    cmd,
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
        except Exception:
            pass


def cmd_list(limit: int) -> int:
    if not shutil.which("cliphist"):
        sys.stdout.write(json.dumps({
            "available": False,
            "error": "cliphist not installed",
            "items": [],
        }) + "\n")
        return 0

    ensure_watchers_running()

    proc = subprocess.run(
        ["cliphist", "list"],
        capture_output=True,
        text=True,
        errors="replace",
        timeout=5,
    )
    if proc.returncode != 0:
        sys.stdout.write(json.dumps({
            "available": True,
            "error": "Failed to read cliphist database",
            "items": [],
        }) + "\n")
        return 0

    items: list[dict[str, object]] = []
    for raw_line in proc.stdout.splitlines():
        if not raw_line:
            continue
        tab_idx = raw_line.find("\t")
        if tab_idx <= 0:
            continue
        clip_id = raw_line[:tab_idx].strip()
        preview = raw_line[tab_idx + 1:]
        if not clip_id.isdigit():
            continue

        m = BINARY_RE.match(preview.strip())
        if m:
            meta = m.group(1).strip()
            is_image = any(ext in meta.lower() for ext in ("png", "jpg", "jpeg", "webp", "bmp", "gif", "image"))
            items.append({
                "id": clip_id,
                "preview": f"Image ({meta})" if is_image else f"Binary ({meta})",
                "meta": meta,
                "isImage": is_image,
            })
        else:
            clean = preview.strip()
            if len(clean) > MAX_PREVIEW_LEN:
                clean = clean[:MAX_PREVIEW_LEN - 1] + "…"
            items.append({
                "id": clip_id,
                "preview": clean,
                "meta": f"{len(preview)} chars",
                "isImage": False,
            })
        if len(items) >= limit:
            break

    sys.stdout.write(json.dumps({
        "available": True,
        "error": "",
        "items": items,
    }, ensure_ascii=False) + "\n")
    return 0


def cmd_copy(clip_id: str) -> int:
    if not clip_id.isdigit():
        return 2
    if not shutil.which("cliphist") or not shutil.which("wl-copy"):
        return 1

    dec = subprocess.run(
        ["cliphist", "decode", clip_id],
        capture_output=True,
        timeout=5,
    )
    if dec.returncode != 0:
        return 1

    # Spawn wl-copy detached so it stays alive to serve Wayland paste requests
    # without blocking this helper or keeping a QML Process open.
    p = subprocess.Popen(
        ["wl-copy"],
        stdin=subprocess.PIPE,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    assert p.stdin is not None
    try:
        p.stdin.write(dec.stdout)
        p.stdin.close()
    except BrokenPipeError:
        pass
    return 0


def cmd_preview(clip_id: str) -> int:
    if not clip_id.isdigit() or not shutil.which("cliphist"):
        sys.stdout.write(json.dumps({"ok": False, "path": ""}) + "\n")
        return 0

    dec = subprocess.run(
        ["cliphist", "decode", clip_id],
        capture_output=True,
        timeout=5,
    )
    if dec.returncode != 0 or not dec.stdout:
        sys.stdout.write(json.dumps({"ok": False, "path": ""}) + "\n")
        return 0

    head = dec.stdout[:16]
    ext = ""
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        ext = ".png"
    elif head.startswith(b"\xff\xd8\xff"):
        ext = ".jpg"
    elif head[:4] == b"RIFF" and len(head) >= 12 and head[8:12] == b"WEBP":
        ext = ".webp"
    elif head.startswith((b"GIF87a", b"GIF89a")):
        ext = ".gif"
    elif head.startswith(b"BM"):
        ext = ".bmp"

    if not ext:
        sys.stdout.write(json.dumps({"ok": False, "path": ""}) + "\n")
        return 0

    pdir = runtime_preview_dir()
    # Keep at most 1 ephemeral preview file to keep runtime tmpfs near zero
    cleanup_previews()
    out_file = pdir / f"clip-{clip_id}{ext}"
    out_file.write_bytes(dec.stdout)
    try:
        os.chmod(out_file, 0o600)
    except OSError:
        pass
    sys.stdout.write(json.dumps({"ok": True, "path": str(out_file)}) + "\n")
    return 0


def cmd_delete(clip_id: str) -> int:
    if not clip_id.isdigit() or not shutil.which("cliphist"):
        return 2
    # cliphist delete reads the full "id\t..." line from stdin
    lst = subprocess.run(
        ["cliphist", "list"],
        capture_output=True,
        text=True,
        errors="replace",
        timeout=5,
    )
    if lst.returncode != 0:
        return 1
    target_line = ""
    prefix = clip_id + "\t"
    for line in lst.stdout.splitlines():
        if line.startswith(prefix):
            target_line = line + "\n"
            break
    if not target_line:
        return 0
    proc = subprocess.run(
        ["cliphist", "delete"],
        input=target_line,
        text=True,
        capture_output=True,
        timeout=5,
    )
    return 0 if proc.returncode == 0 else 1


def cmd_clear() -> int:
    cleanup_previews()
    if not shutil.which("cliphist"):
        return 1
    proc = subprocess.run(["cliphist", "wipe"], capture_output=True, timeout=5)
    return 0 if proc.returncode == 0 else 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="On-demand cliphist helper for arch-dotfiles.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_list = sub.add_parser("list")
    p_list.add_argument("--limit", type=int, default=60)

    p_copy = sub.add_parser("copy")
    p_copy.add_argument("id")

    p_prev = sub.add_parser("preview")
    p_prev.add_argument("id")

    p_del = sub.add_parser("delete")
    p_del.add_argument("id")

    sub.add_parser("clear")
    sub.add_parser("cleanup")

    args = parser.parse_args(argv)
    if args.cmd == "list":
        return cmd_list(max(1, min(200, args.limit)))
    if args.cmd == "copy":
        return cmd_copy(args.id)
    if args.cmd == "preview":
        return cmd_preview(args.id)
    if args.cmd == "delete":
        return cmd_delete(args.id)
    if args.cmd == "clear":
        return cmd_clear()
    if args.cmd == "cleanup":
        cleanup_previews()
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
