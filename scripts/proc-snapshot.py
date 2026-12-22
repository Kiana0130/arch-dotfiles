#!/usr/bin/env python3
"""
Direct /proc process & resource reader for Quickshell TaskManager (Phase 5).

- Reads /proc directly (ZERO `ps` subprocesses).
- Computes true CPU% from counter deltas between consecutive samples.
- Streams JSON snapshots ONLY while TaskManager.qml is open (`--stream --interval 2.0`),
  exiting immediately when the tab closes.
- Protects system, root-owned, shell, and critical desktop processes.
"""

from __future__ import annotations

import argparse
import json
import os
import signal
import sys
import time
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

PAGE_SIZE_KB = os.sysconf("SC_PAGE_SIZE") // 1024
MY_UID = os.getuid()
MY_PID = os.getpid()
MY_PPID = os.getppid()


def read_cpu_totals() -> tuple[int, int]:
    """Returns (total_jiffies, idle_jiffies) from /proc/stat."""
    with open("/proc/stat", "r", encoding="utf-8") as fh:
        first = fh.readline().split()
    if len(first) < 5 or first[0] != "cpu":
        return 0, 0
    vals = [int(x) for x in first[1:]]
    idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
    return sum(vals), idle


def read_mem_info() -> tuple[int, int]:
    """Returns (mem_total_kb, mem_used_kb) from /proc/meminfo."""
    total = 0
    avail = 0
    with open("/proc/meminfo", "r", encoding="utf-8") as fh:
        for line in fh:
            if line.startswith("MemTotal:"):
                total = int(line.split()[1])
            elif line.startswith("MemAvailable:"):
                avail = int(line.split()[1])
            if total and avail:
                break
    used = max(0, total - avail)
    return total, used


def parse_proc_stat(pid: int) -> tuple[str, int, int, int] | None:
    """
    Returns (comm, proc_cpu_jiffies, start_time_jiffies, rss_pages) for pid,
    or None if process exited or unreadable.
    """
    try:
        raw = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    rparen = raw.rfind(")")
    lparen = raw.find("(")
    if lparen == -1 or rparen == -1 or rparen <= lparen:
        return None
    comm = raw[lparen + 1 : rparen]
    fields = raw[rparen + 2 :].split()
    # fields[0] is field 3 (state); utime=field 14 -> idx 11; stime=field 15 -> idx 12;
    # starttime=field 22 -> idx 19; rss=field 24 -> idx 21
    if len(fields) < 22:
        return None
    try:
        utime = int(fields[11])
        stime = int(fields[12])
        starttime = int(fields[19])
        rss_pages = int(fields[21])
    except ValueError:
        return None
    return comm, utime + stime, starttime, max(0, rss_pages)


def read_proc_uid(pid: int) -> int | None:
    try:
        with open(f"/proc/{pid}/status", "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.startswith("Uid:"):
                    return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        return None
    return None


def sample_raw_procs() -> dict[int, tuple[str, int, int, int, int]]:
    """Returns map: pid -> (comm, cpu_jiffies, starttime, rss_kb, uid)."""
    out: dict[int, tuple[str, int, int, int, int]] = {}
    try:
        entries = os.listdir("/proc")
    except OSError:
        return out

    for name in entries:
        if not name.isdigit():
            continue
        pid = int(name)
        parsed = parse_proc_stat(pid)
        if parsed is None:
            continue
        uid = read_proc_uid(pid)
        if uid is None:
            continue
        comm, cpu_jiffies, starttime, rss_pages = parsed
        out[pid] = (comm, cpu_jiffies, starttime, rss_pages * PAGE_SIZE_KB, uid)
    return out


def build_snapshot(
    prev_total: int,
    prev_idle: int,
    prev_procs: dict[int, tuple[str, int, int, int, int]],
    cur_total: int,
    cur_idle: int,
    cur_procs: dict[int, tuple[str, int, int, int, int]],
    limit: int,
) -> dict[str, object]:
    delta_total = max(1, cur_total - prev_total)
    delta_idle = max(0, cur_idle - prev_idle)
    sys_cpu_pct = round(max(0.0, min(100.0, (1.0 - (delta_idle / delta_total)) * 100.0)), 1)

    mem_total_kb, mem_used_kb = read_mem_info()
    mem_pct = round((mem_used_kb * 100.0 / mem_total_kb), 1) if mem_total_kb > 0 else 0.0

    rows = []
    for pid, (comm, cur_jiffies, starttime, rss_kb, uid) in cur_procs.items():
        prev_entry = prev_procs.get(pid)
        if prev_entry is not None and prev_entry[2] == starttime:
            delta_proc = max(0, cur_jiffies - prev_entry[1])
            cpu_pct = round(min(100.0, (delta_proc * 100.0) / delta_total), 1)
        else:
            cpu_pct = 0.0

        is_protected = (
            pid <= 1
            or pid == MY_PID
            or pid == MY_PPID
            or uid != MY_UID
            or comm.lower() in PROTECTED_NAMES
        )

        rows.append({
            "pid": pid,
            "name": comm,
            "startTime": str(starttime),
            "cpuPercent": cpu_pct,
            "rssMb": round(rss_kb / 1024.0, 1),
            "protected": is_protected,
        })

    rows.sort(key=lambda r: (r["cpuPercent"], r["rssMb"]), reverse=True)

    return {
        "systemCpuPercent": sys_cpu_pct,
        "memUsedMb": round(mem_used_kb / 1024.0, 1),
        "memTotalMb": round(mem_total_kb / 1024.0, 1),
        "memPercent": mem_pct,
        "processCount": len(cur_procs),
        "processes": rows[:limit],
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Direct /proc delta snapshot reader for TaskManager.")
    parser.add_argument("--stream", action="store_true", help="Continuously emit JSON lines at --interval")
    parser.add_argument("--once", action="store_true", help="Emit a single delta snapshot and exit")
    parser.add_argument("--interval", type=float, default=2.0, help="Sampling interval in seconds (min 2.0)")
    parser.add_argument("--limit", type=int, default=25, help="Top N processes to emit (default: 25)")
    args = parser.parse_args(argv)

    # Enforce minimum 2.0s polling interval in streaming mode per Phase 5 specification
    interval = max(2.0, args.interval)
    limit = max(5, min(100, args.limit))

    stop_requested = False

    def handle_stop(_signum, _frame):
        nonlocal stop_requested
        stop_requested = True

    signal.signal(signal.SIGTERM, handle_stop)
    signal.signal(signal.SIGINT, handle_stop)

    prev_total, prev_idle = read_cpu_totals()
    prev_procs = sample_raw_procs()

    if args.once or not args.stream:
        time.sleep(0.25)
        cur_total, cur_idle = read_cpu_totals()
        cur_procs = sample_raw_procs()
        snap = build_snapshot(prev_total, prev_idle, prev_procs, cur_total, cur_idle, cur_procs, limit)
        sys.stdout.write(json.dumps(snap) + "\n")
        sys.stdout.flush()
        return 0

    # Immediate warm-up delta (0.3s) so UI populates quickly when opened, then 2.0s cadence
    time.sleep(0.3)
    while not stop_requested:
        cur_total, cur_idle = read_cpu_totals()
        cur_procs = sample_raw_procs()
        snap = build_snapshot(prev_total, prev_idle, prev_procs, cur_total, cur_idle, cur_procs, limit)
        try:
            sys.stdout.write(json.dumps(snap) + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            break
        prev_total, prev_idle, prev_procs = cur_total, cur_idle, cur_procs

        # Sleep in short slices to react promptly to SIGTERM when tab closes
        slept = 0.0
        while not stop_requested and slept < interval:
            step = min(0.2, interval - slept)
            time.sleep(step)
            slept += step

    return 0


if __name__ == "__main__":
    sys.exit(main())
