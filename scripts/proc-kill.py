#!/usr/bin/env python3
"""
Safe process signal helper for Quickshell TaskManager (Phase 5).

Safety guards:
- Rejects PID <= 1, self, parent, and processes owned by other UIDs (e.g. root).
- Protects critical desktop/system processes (Hyprland, systemd, dbus, pipewire, quickshell, etc.).
- Validates /proc/<pid>/stat starttime (field 22) to prevent killing a reused PID.
"""

from __future__ import annotations

import argparse
import json
import os
import signal
import sys
from pathlib import Path

PROTECTED_NAMES = {
    "systemd",
    "init",
    "kthreadd",
    "hyprland",
    "quickshell",
    "dbus-broker",
    "dbus-daemon",
    "pipewire",
    "wireplumber",
    "pipewire-pulse",
    "polkitd",
    "login",
    "sshd",
    "sddm",
    "greetd",
    "networkmanager",
    "bluetoothd",
}


def emit(ok: bool, message: str) -> int:
    sys.stdout.write(json.dumps({"ok": ok, "message": message}) + "\n")
    return 0 if ok else 1


def read_stat_identity(pid: int) -> tuple[str, str] | None:
    try:
        raw = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    lparen = raw.find("(")
    rparen = raw.rfind(")")
    if lparen == -1 or rparen == -1 or rparen <= lparen:
        return None
    comm = raw[lparen + 1 : rparen]
    fields = raw[rparen + 2 :].split()
    if len(fields) < 20:
        return None
    return comm, fields[19]


def read_uid(pid: int) -> int | None:
    try:
        with open(f"/proc/{pid}/status", "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.startswith("Uid:"):
                    return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        return None
    return None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Safely send SIGTERM or SIGKILL with PID start-time verification.")
    parser.add_argument("--pid", type=int, required=True)
    parser.add_argument("--starttime", type=str, required=True)
    parser.add_argument("--signal", choices=["TERM", "KILL"], default="TERM")
    args = parser.parse_args(argv)

    pid = args.pid
    if pid <= 1 or pid == os.getpid() or pid == os.getppid():
        return emit(False, f"Refused: PID {pid} is protected")

    uid = read_uid(pid)
    if uid is None:
        return emit(False, f"Process {pid} no longer exists")
    if uid != os.getuid():
        return emit(False, f"Refused: PID {pid} is not owned by current user")

    ident = read_stat_identity(pid)
    if ident is None:
        return emit(False, f"Process {pid} exited before signaling")

    comm, actual_starttime = ident
    if comm.lower() in PROTECTED_NAMES:
        return emit(False, f"Refused: '{comm}' is a protected desktop/system process")

    if actual_starttime != args.starttime:
        return emit(False, f"Refused: PID {pid} start time changed (PID reused)")

    sig = signal.SIGKILL if args.signal == "KILL" else signal.SIGTERM
    try:
        os.kill(pid, sig)
    except ProcessLookupError:
        return emit(False, f"Process {pid} already exited")
    except PermissionError:
        return emit(False, f"Permission denied signaling PID {pid}")

    return emit(True, f"Sent SIG{args.signal} to {comm} ({pid})")


if __name__ == "__main__":
    sys.exit(main())
