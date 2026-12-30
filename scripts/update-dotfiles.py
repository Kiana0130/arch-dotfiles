#!/usr/bin/env python3
"""
Safe on-demand GitHub update checker & applier for arch-dotfiles.

- Zero background polling; runs ONLY when triggered from Settings -> Updates.
- Refuses to overwrite uncommitted local changes.
- Uses strict fast-forward merges (`git merge --ff-only`).
- Rebuilds `rust-helpers` automatically only if Rust files changed or binary is missing.
- Validates Hyprland config before calling `hyprctl reload`.
- Schedules a detached Quickshell restart (`systemd-run --user --on-active=1`) so
  the UI receives the JSON result cleanly before restarting.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


def run_cmd(
    cmd: list[str],
    cwd: Path | None = None,
    timeout: int = 20,
    env: dict[str, str] | None = None,
) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            cwd=str(cwd) if cwd else None,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=env,
        )
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except subprocess.TimeoutExpired:
        return 124, "", f"Command timed out: {' '.join(cmd)}"
    except FileNotFoundError:
        return 127, "", f"Command not found: {cmd[0]}"
    except Exception as exc:
        return 1, "", str(exc)


def emit(payload: dict[str, object]) -> int:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()
    return 0


def git_info() -> tuple[bool, str, str, list[str], str]:
    rc, branch, err = run_cmd(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=REPO_ROOT)
    if rc != 0 or not branch or branch == "HEAD":
        return False, "", "", [], err or "Detached HEAD or not a git repository"

    rc_c, cur_short, err_c = run_cmd(["git", "rev-parse", "--short", "HEAD"], cwd=REPO_ROOT)
    if rc_c != 0:
        return False, branch, "", [], err_c or "Failed to read current commit"

    rc_s, porcelain, _ = run_cmd(["git", "status", "--porcelain"], cwd=REPO_ROOT)
    dirty_lines = [ln for ln in porcelain.splitlines() if ln.strip()] if rc_s == 0 else []
    return True, branch, cur_short, dirty_lines, ""


def cmd_check() -> int:
    ok, branch, cur_short, dirty_lines, err = git_info()
    if not ok:
        return emit({
            "ok": False,
            "action": "check",
            "message": f"Git check failed: {err}",
        })

    rc_f, _, err_f = run_cmd(["git", "fetch", "--quiet", "origin", branch], cwd=REPO_ROOT, timeout=20)
    if rc_f != 0:
        return emit({
            "ok": False,
            "action": "check",
            "branch": branch,
            "currentCommit": cur_short,
            "dirty": len(dirty_lines) > 0,
            "dirtyCount": len(dirty_lines),
            "message": f"Cannot reach GitHub (offline or fetch failed): {err_f or 'network error'}",
        })

    remote_ref = f"origin/{branch}"
    _, remote_short, _ = run_cmd(["git", "rev-parse", "--short", remote_ref], cwd=REPO_ROOT)
    _, behind_str, _ = run_cmd(["git", "rev-list", "--count", f"HEAD..{remote_ref}"], cwd=REPO_ROOT)
    _, ahead_str, _ = run_cmd(["git", "rev-list", "--count", f"{remote_ref}..HEAD"], cwd=REPO_ROOT)
    _, log_out, _ = run_cmd(["git", "log", "--oneline", "-n", "6", f"HEAD..{remote_ref}"], cwd=REPO_ROOT)

    behind = int(behind_str) if behind_str.isdigit() else 0
    ahead = int(ahead_str) if ahead_str.isdigit() else 0
    commits = [ln.strip() for ln in log_out.splitlines() if ln.strip()]
    dirty = len(dirty_lines) > 0

    if behind > 0:
        msg = f"{behind} new update{'s' if behind != 1 else ''} available on origin/{branch}"
        if dirty:
            msg += f" ({len(dirty_lines)} local uncommitted change{'s' if len(dirty_lines) != 1 else ''})"
    else:
        msg = f"Up to date with origin/{branch} ({cur_short})"

    return emit({
        "ok": True,
        "action": "check",
        "branch": branch,
        "currentCommit": cur_short,
        "remoteCommit": remote_short or cur_short,
        "behind": behind,
        "ahead": ahead,
        "dirty": dirty,
        "dirtyCount": len(dirty_lines),
        "commits": commits,
        "message": msg,
    })


def verify_hyprland() -> tuple[bool, str]:
    if not shutil.which("Hyprland"):
        return True, "Hyprland binary not found; skipped verify"
    with tempfile.TemporaryDirectory(prefix="hypr-upd-") as td:
        env = os.environ.copy()
        env["XDG_RUNTIME_DIR"] = td
        rc, out, err = run_cmd(
            ["Hyprland", "--verify-config", "-c", str(REPO_ROOT / "hyprland" / "hyprland.lua")],
            cwd=REPO_ROOT,
            timeout=15,
            env=env,
        )
        if rc != 0:
            return False, (err or out or "Hyprland config verification failed")[:240]
        return True, "config ok"


def cmd_apply(no_restart: bool = False) -> int:
    ok, branch, cur_short, dirty_lines, err = git_info()
    if not ok:
        return emit({"ok": False, "action": "apply", "message": f"Git error: {err}"})

    if dirty_lines:
        return emit({
            "ok": False,
            "action": "apply",
            "branch": branch,
            "currentCommit": cur_short,
            "dirty": True,
            "dirtyCount": len(dirty_lines),
            "message": f"Update blocked: {len(dirty_lines)} uncommitted local change(s). Commit or stash them first.",
        })

    rc_f, _, err_f = run_cmd(["git", "fetch", "--quiet", "origin", branch], cwd=REPO_ROOT, timeout=25)
    if rc_f != 0:
        return emit({
            "ok": False,
            "action": "apply",
            "branch": branch,
            "currentCommit": cur_short,
            "message": f"Failed to fetch from GitHub: {err_f or 'network error'}",
        })

    remote_ref = f"origin/{branch}"
    _, before_full, _ = run_cmd(["git", "rev-parse", "HEAD"], cwd=REPO_ROOT)
    _, remote_full, _ = run_cmd(["git", "rev-parse", remote_ref], cwd=REPO_ROOT)

    if before_full == remote_full:
        return emit({
            "ok": True,
            "action": "apply",
            "updated": False,
            "branch": branch,
            "currentCommit": cur_short,
            "remoteCommit": cur_short,
            "behind": 0,
            "rebuiltRust": False,
            "reloadedHyprland": False,
            "restartingQuickshell": False,
            "message": f"Already up to date ({cur_short}).",
        })

    rc_m, _, err_m = run_cmd(["git", "merge", "--ff-only", remote_ref], cwd=REPO_ROOT, timeout=20)
    if rc_m != 0:
        return emit({
            "ok": False,
            "action": "apply",
            "branch": branch,
            "currentCommit": cur_short,
            "message": f"Fast-forward merge failed (diverged branch): {err_m}",
        })

    _, after_short, _ = run_cmd(["git", "rev-parse", "--short", "HEAD"], cwd=REPO_ROOT)
    _, diff_out, _ = run_cmd(["git", "diff", "--name-only", f"{before_full}..HEAD"], cwd=REPO_ROOT)
    changed_files = [ln.strip() for ln in diff_out.splitlines() if ln.strip()]

    # Rebuild Rust helper binary if rust-helpers/ changed or binary missing
    rebuilt_rust = False
    rust_manifest = REPO_ROOT / "rust-helpers" / "Cargo.toml"
    rust_bin = REPO_ROOT / "rust-helpers" / "target" / "release" / "arch-dotfiles-helper"
    rust_changed = any(f.startswith("rust-helpers/") for f in changed_files)
    if rust_manifest.is_file() and (rust_changed or not rust_bin.is_file()) and shutil.which("cargo"):
        rc_b, _, err_b = run_cmd(
            ["cargo", "build", "--release", "--manifest-path", str(rust_manifest)],
            cwd=REPO_ROOT,
            timeout=180,
        )
        if rc_b == 0:
            rebuilt_rust = True
        else:
            return emit({
                "ok": False,
                "action": "apply",
                "updated": True,
                "branch": branch,
                "currentCommit": after_short,
                "remoteCommit": after_short,
                "behind": 0,
                "message": f"Pulled {after_short}, but Rust helper build failed: {err_b[:180]}",
            })

    # Verify & reload Hyprland if hyprland/ files changed
    reloaded_hypr = False
    hypr_changed = any(f.startswith("hyprland/") for f in changed_files)
    if hypr_changed:
        v_ok, v_msg = verify_hyprland()
        if not v_ok:
            return emit({
                "ok": False,
                "action": "apply",
                "updated": True,
                "branch": branch,
                "currentCommit": after_short,
                "remoteCommit": after_short,
                "behind": 0,
                "rebuiltRust": rebuilt_rust,
                "message": f"Pulled {after_short}, but Hyprland verify failed: {v_msg}",
            })
        if shutil.which("hyprctl"):
            rc_h, _, _ = run_cmd(["hyprctl", "reload"], timeout=10)
            reloaded_hypr = rc_h == 0

    # Schedule detached Quickshell restart so the UI finishes rendering success state first
    restarting_qs = False
    qs_changed = any(f.startswith(("quickshell/", "scripts/", "rust-helpers/")) for f in changed_files)
    if not no_restart and qs_changed and shutil.which("systemd-run") and shutil.which("systemctl"):
        rc_is, _, _ = run_cmd(["systemctl", "--user", "is-active", "--quiet", "arch-dotfiles-quickshell.service"])
        if rc_is == 0:
            rc_r, _, _ = run_cmd([
                "systemd-run", "--user", "--collect", "--quiet",
                "--on-active=1",
                "--unit=arch-dotfiles-qs-reload",
                "systemctl", "--user", "restart", "arch-dotfiles-quickshell.service",
            ])
            restarting_qs = rc_r == 0

    steps = [f"Updated {cur_short} → {after_short}"]
    if rebuilt_rust:
        steps.append("Rust helper rebuilt")
    if reloaded_hypr:
        steps.append("Hyprland reloaded")
    if restarting_qs:
        steps.append("reloading Quickshell...")

    return emit({
        "ok": True,
        "action": "apply",
        "updated": True,
        "branch": branch,
        "currentCommit": after_short,
        "remoteCommit": after_short,
        "behind": 0,
        "ahead": 0,
        "dirty": False,
        "dirtyCount": 0,
        "commits": [],
        "rebuiltRust": rebuilt_rust,
        "reloadedHyprland": reloaded_hypr,
        "restartingQuickshell": restarting_qs,
        "message": " • ".join(steps),
    })


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check and apply GitHub updates for arch-dotfiles.")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true", help="Check GitHub origin for new commits.")
    group.add_argument("--apply", action="store_true", help="Fast-forward pull, build if needed, and reload.")
    parser.add_argument("--no-restart", action="store_true", help="Skip detached Quickshell restart (for tests).")
    args = parser.parse_args(argv)

    if args.check:
        return cmd_check()
    return cmd_apply(no_restart=args.no_restart)


if __name__ == "__main__":
    sys.exit(main())
