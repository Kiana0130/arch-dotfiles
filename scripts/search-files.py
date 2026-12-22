#!/usr/bin/env python3
"""
On-demand user file search helper for Quickshell Search utility (Phase 5).
Runs ONLY when invoked by a user query — never as a background indexing daemon.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

SKIP_DIRS = {
    ".git",
    ".hg",
    ".svn",
    "node_modules",
    "__pycache__",
    ".venv",
    "venv",
    ".cache",
    ".local",
    ".cargo",
    ".rustup",
    "target",
    "build",
    "dist",
}

DEFAULT_SUBDIRS = ("Documents", "Downloads", "Projects", "Desktop", "Pictures")


def default_roots(home: Path) -> list[Path]:
    roots: list[Path] = []
    for sub in DEFAULT_SUBDIRS:
        candidate = home / sub
        if candidate.is_dir():
            roots.append(candidate)
    return roots


def search_files(query: str, roots: list[Path], max_depth: int, max_results: int) -> list[dict[str, str]]:
    needle = query.strip().lower()
    if not needle:
        return []

    home = Path.home()
    results: list[dict[str, str]] = []
    seen: set[str] = set()

    for root in roots:
        if not root.is_dir():
            continue
        root_str = str(root)
        base_depth = root_str.rstrip(os.sep).count(os.sep)

        for current_root, dirnames, filenames in os.walk(root_str, followlinks=False):
            cur_depth = current_root.rstrip(os.sep).count(os.sep) - base_depth
            # Prune hidden/heavy dirs and stop descending beyond max_depth
            if cur_depth >= max_depth:
                dirnames[:] = []
            else:
                dirnames[:] = sorted(
                    d for d in dirnames
                    if d not in SKIP_DIRS and not d.startswith(".")
                )

            for dname in dirnames:
                if needle in dname.lower():
                    full = os.path.join(current_root, dname)
                    if full not in seen:
                        seen.add(full)
                        try:
                            rel = os.path.relpath(full, str(home))
                        except ValueError:
                            rel = full
                        results.append({
                            "name": dname,
                            "path": full,
                            "relPath": rel,
                            "kind": "dir",
                        })
                        if len(results) >= max_results:
                            return results

            for fname in sorted(filenames):
                if fname.startswith("."):
                    continue
                if needle in fname.lower():
                    full = os.path.join(current_root, fname)
                    if full not in seen:
                        seen.add(full)
                        try:
                            rel = os.path.relpath(full, str(home))
                        except ValueError:
                            rel = full
                        results.append({
                            "name": fname,
                            "path": full,
                            "relPath": rel,
                            "kind": "file",
                        })
                        if len(results) >= max_results:
                            return results

    return results


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="On-demand local file search for arch-dotfiles.")
    parser.add_argument("query", type=str, help="Case-insensitive filename substring query")
    parser.add_argument("--root", action="append", type=Path, default=None, help="Explicit search root(s)")
    parser.add_argument("--max-depth", type=int, default=4, help="Maximum directory traversal depth (default: 4)")
    parser.add_argument("--limit", type=int, default=25, help="Maximum result count (default: 25)")
    args = parser.parse_args(argv)

    roots = args.root if args.root else default_roots(Path.home())
    matches = search_files(args.query, roots, max(1, args.max_depth), max(1, min(100, args.limit)))
    payload = {
        "query": args.query,
        "roots": [str(r) for r in roots],
        "results": matches,
    }
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
