#!/usr/bin/env python3
"""
Real 10-band PipeWire/EasyEffects equalizer backend for arch-dotfiles (Stage 5).

Adapted from Serpantinum's `equalizer.sh` mechanism:
- Maps 10 frequency bands (32, 63, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz)
  onto EasyEffects' 32-band IIR output equalizer (indices 0, 3, 6, ..., 27).
- Range: -12.0 dB .. +12.0 dB per band.
- Atomically writes `~/.local/share/easyeffects/output/arch_dotfiles_eq.json`.
- Automatically enables global bypass (`easyeffects -b 1`) when all 10 bands
  are flat (0.0 dB) so zero unnecessary DSP CPU is spent when flat.
- Starts EasyEffects in `--service-mode` via `systemd-run --user` (so it does
  not die when this helper exits) only when a non-flat curve is applied.
- Reports honest JSON status (never fakes audio processing if EasyEffects is absent).
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PRESET_NAME = "arch_dotfiles_eq"
BAND_FREQS_32 = [
    32, 40, 50, 63, 80, 100, 125, 160,
    200, 250, 315, 400, 500, 630, 800,
    1000, 1250, 1600, 2000, 2500, 3150,
    4000, 5000, 6300, 8000, 10000, 12500,
    16000, 20000, 22000, 24000, 24000,
]
SLIDER_TO_BAND32 = {
    0: 0,   # 32 Hz
    1: 3,   # 63 Hz
    2: 6,   # 125 Hz
    3: 9,   # 250 Hz
    4: 12,  # 500 Hz
    5: 15,  # 1 kHz
    6: 18,  # 2 kHz
    7: 21,  # 4 kHz
    8: 24,  # 8 kHz
    9: 27,  # 16 kHz
}


def emit(ok: bool, message: str, **extra: object) -> int:
    payload: dict[str, object] = {"ok": ok, "message": message}
    payload.update(extra)
    sys.stdout.write(json.dumps(payload) + "\n")
    sys.stdout.flush()
    return 0 if ok else 1


def is_easyeffects_running() -> bool:
    res = subprocess.run(
        ["pgrep", "-x", "easyeffects"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    return res.returncode == 0


def ensure_easyeffects_service() -> tuple[bool, str]:
    if is_easyeffects_running():
        return True, "running"

    ee_bin = shutil.which("easyeffects")
    if not ee_bin:
        return False, "easyeffects binary not found in PATH"

    # Prefer detached systemd user scope so EasyEffects stays alive cleanly
    if shutil.which("systemd-run") and shutil.which("systemctl"):
        sys_check = subprocess.run(
            ["systemctl", "--user", "is-system-running"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        if sys_check.returncode in (0, 1):  # running or degraded user systemd
            subprocess.run(
                [
                    "systemd-run",
                    "--user",
                    "--collect",
                    "--quiet",
                    "--unit=arch-dotfiles-easyeffects",
                    "--description=arch-dotfiles EasyEffects audio equalizer service",
                    ee_bin,
                    "--service-mode",
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
    else:
        subprocess.Popen(
            [ee_bin, "--service-mode"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )

    for _ in range(25):
        if is_easyeffects_running():
            time.sleep(0.35)
            return True, "started"
        time.sleep(0.1)

    return False, "EasyEffects service failed to start"


def write_preset_atomic(gains: list[float], bypassed: bool) -> Path:
    data_home = Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local" / "share"))
    preset_dir = data_home / "easyeffects" / "output"
    preset_dir.mkdir(parents=True, exist_ok=True)
    target = preset_dir / f"{PRESET_NAME}.json"

    band_map: dict[str, dict[str, object]] = {}
    band32_to_slider = {b: s for s, b in SLIDER_TO_BAND32.items()}
    for i in range(32):
        gain = gains[band32_to_slider[i]] if i in band32_to_slider else 0.0
        band_map[f"band{i}"] = {
            "frequency": float(BAND_FREQS_32[i]),
            "gain": round(gain, 1),
            "mode": "Bell",
            "mute": False,
            "q": 1.0,
            "solo": False,
            "width": 1.0,
            "slope": "x1",
        }

    preset_obj = {
        "output": {
            "blocklist": [],
            "plugins_order": ["equalizer#0"],
            "equalizer#0": {
                "balance": 0.0,
                "bypass": bypassed,
                "input-gain": 0.0,
                "left": band_map,
                "mode": "IIR",
                "num-bands": 32,
                "output-gain": 0.0,
                "pitch-left": 0.0,
                "pitch-right": 0.0,
                "right": band_map,
                "split-channels": False,
            },
            # Legacy EasyEffects key retained for compatibility with older preset parsers
            "equalizer": {
                "bypass": bypassed,
                "input-gain": 0.0,
                "output-gain": 0.0,
                "left": band_map,
                "right": band_map,
                "mode": "IIR",
                "num-bands": 32,
                "split-channels": False,
            },
        }
    }

    fd, tmp_name = tempfile.mkstemp(prefix=f".{PRESET_NAME}.", suffix=".tmp", dir=str(preset_dir))
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(preset_obj, indent=2) + "\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_path, target)
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise
    return target


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Apply 10-band equalizer via EasyEffects (PipeWire).")
    parser.add_argument("--probe", action="store_true", help="Check backend availability without starting EasyEffects")
    parser.add_argument("--bands", type=str, default="", help="Comma-separated 10 gain values in dB (-12..12)")
    parser.add_argument("--bypass", action="store_true", help="Force bypass on")
    args = parser.parse_args(argv)

    ee_bin = shutil.which("easyeffects")
    cava_bin = shutil.which("cava")

    if args.probe:
        return emit(
            ee_bin is not None,
            "EasyEffects available" if ee_bin else "EasyEffects not installed",
            backend="easyeffects" if ee_bin else "none",
            serviceRunning=is_easyeffects_running(),
            cavaAvailable=cava_bin is not None,
        )

    if not ee_bin:
        return emit(False, "EasyEffects backend not found; equalizer unavailable.", backend="none")

    raw_parts = [p.strip() for p in args.bands.split(",") if p.strip() != ""]
    if len(raw_parts) != 10:
        return emit(False, "Expected exactly 10 comma-separated band gains in dB.", backend="easyeffects")

    try:
        gains = [max(-12.0, min(12.0, round(float(v), 1))) for v in raw_parts]
    except ValueError:
        return emit(False, "Invalid numeric gain value in --bands.", backend="easyeffects")

    is_flat = args.bypass or all(abs(g) < 0.05 for g in gains)

    try:
        preset_path = write_preset_atomic(gains, bypassed=is_flat)
    except Exception as exc:
        return emit(False, f"Failed to write EasyEffects preset: {exc}", backend="easyeffects")

    # When flat and EasyEffects isn't running, stay bypassed without spawning EasyEffects
    if is_flat and not is_easyeffects_running():
        return emit(
            True,
            "Flat 0.0 dB (bypassed)",
            backend="easyeffects",
            bypassed=True,
            serviceRunning=False,
            presetPath=str(preset_path),
        )

    started_ok, start_note = ensure_easyeffects_service()
    if not started_ok:
        return emit(False, start_note, backend="easyeffects", bypassed=is_flat)

    # Load preset and set global bypass state cleanly
    load_res = subprocess.run(
        [ee_bin, "-l", PRESET_NAME],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
        text=True,
        timeout=6,
        check=False,
    )
    subprocess.run(
        [ee_bin, "-b", "1" if is_flat else "2"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=6,
        check=False,
    )

    if load_res.returncode != 0:
        err = (load_res.stderr or "").strip() or f"easyeffects -l exited {load_res.returncode}"
        return emit(False, err, backend="easyeffects", bypassed=is_flat)

    return emit(
        True,
        "Flat 0.0 dB • Bypassed" if is_flat else f"Applied via EasyEffects ({start_note})",
        backend="easyeffects",
        bypassed=is_flat,
        serviceRunning=True,
        presetPath=str(preset_path),
    )


if __name__ == "__main__":
    sys.exit(main())
