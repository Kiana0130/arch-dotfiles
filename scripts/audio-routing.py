#!/usr/bin/env python3
"""
Lightweight on-demand PipeWire / PulseAudio per-application audio router for arch-dotfiles.

Uses `pactl -f json` (via pipewire-pulse) with zero background daemon or polling.
Allows routing individual playback streams (e.g. Spotify -> Bluetooth Headphones,
Brave/YouTube -> Built-in Laptop Speaker) simultaneously alongside per-sink &
per-app volume/mute controls.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys


def run_pactl(args: list[str], timeout: int = 5) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            ["pactl", *args],
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        return proc.returncode, proc.stdout, proc.stderr.strip()
    except FileNotFoundError:
        return 127, "", "pactl not installed"
    except subprocess.TimeoutExpired:
        return 124, "", "pactl timed out"
    except Exception as exc:
        return 1, "", str(exc)


def emit(payload: dict[str, object]) -> int:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()
    return 0


def avg_volume_percent(vol_obj: object) -> int:
    if not isinstance(vol_obj, dict) or not vol_obj:
        return 0
    vals: list[int] = []
    for ch in vol_obj.values():
        if isinstance(ch, dict):
            vp = str(ch.get("value_percent", ""))
            m = re.search(r"(\d+)\s*%", vp)
            if m:
                vals.append(int(m.group(1)))
    if not vals:
        return 0
    return max(0, min(150, round(sum(vals) / len(vals))))


def classify_sink(name: str, desc: str, props: dict) -> tuple[str, str]:
    name_l = name.lower()
    desc_l = desc.lower()
    bus = str(props.get("device.bus", "")).lower()
    form = str(props.get("device.form_factor", "")).lower()
    nick = str(props.get("node.nick", "") or props.get("device.nick", "") or "").strip()

    if "bluez" in name_l or bus == "bluetooth" or "bluetooth" in desc_l:
        label = nick or desc
        label = re.sub(r"\s*\(a2dp[^)]*\)", "", label, flags=re.IGNORECASE).strip()
        return "bluetooth", (label[:22] if label else "Bluetooth")

    if "easyeffects" in name_l or "easyeffects" in desc_l:
        return "effects", "EasyEffects"

    if "hdmi" in name_l or "hdmi" in desc_l or "displayport" in desc_l:
        return "hdmi", (nick[:22] if nick else "HDMI / DP")

    if bus == "usb" or "usb" in name_l:
        label = nick or desc or "USB Audio"
        return "usb", label[:22]

    if form in ("headphone", "headset") or "headphone" in desc_l or "headset" in desc_l:
        return "headphone", (nick[:22] if nick else "Headphones")

    if "speaker" in desc_l or "built-in" in desc_l or "analog" in desc_l or "pci-" in name_l:
        return "speaker", "Laptop Speaker"

    return "other", (nick or desc or name)[:22]


def cmd_list() -> int:
    rc_s, out_s, err_s = run_pactl(["-f", "json", "list", "sinks"])
    if rc_s != 0:
        return emit({
            "ok": False,
            "sinks": [],
            "streams": [],
            "defaultSinkName": "",
            "message": f"Audio backend unavailable: {err_s or 'pactl error'}",
        })

    rc_i, out_i, _ = run_pactl(["-f", "json", "list", "sink-inputs"])
    rc_d, out_d, _ = run_pactl(["get-default-sink"])
    default_sink = out_d.strip() if rc_d == 0 else ""

    try:
        raw_sinks = json.loads(out_s) if out_s.strip() else []
    except json.JSONDecodeError:
        raw_sinks = []

    try:
        raw_inputs = json.loads(out_i) if (rc_i == 0 and out_i.strip()) else []
    except json.JSONDecodeError:
        raw_inputs = []

    sinks: list[dict[str, object]] = []
    sink_index_to_name: dict[int, str] = {}
    sink_index_to_short: dict[int, str] = {}

    for s in raw_sinks:
        if not isinstance(s, dict):
            continue
        idx = int(s.get("index", -1))
        name = str(s.get("name", ""))
        desc = str(s.get("description", "") or name)
        props = s.get("properties") if isinstance(s.get("properties"), dict) else {}
        if not name or name.endswith(".monitor"):
            continue
        kind, short_name = classify_sink(name, desc, props)
        vol = avg_volume_percent(s.get("volume"))
        muted = bool(s.get("mute", False))
        is_def = name == default_sink
        state = str(s.get("state", "IDLE")).upper()

        sink_index_to_name[idx] = name
        sink_index_to_short[idx] = short_name
        sinks.append({
            "index": idx,
            "name": name,
            "description": desc,
            "shortName": short_name,
            "kind": kind,
            "volume": vol,
            "muted": muted,
            "isDefault": is_def,
            "state": state,
        })

    # Put default sink first, then bluetooth/speaker, then others
    kind_order = {"bluetooth": 0, "speaker": 1, "headphone": 2, "usb": 3, "hdmi": 4, "effects": 5, "other": 6}
    sinks.sort(key=lambda item: (0 if item["isDefault"] else 1, kind_order.get(str(item["kind"]), 9), str(item["shortName"]).lower()))

    streams: list[dict[str, object]] = []
    for inp in raw_inputs:
        if not isinstance(inp, dict):
            continue
        props = inp.get("properties") if isinstance(inp.get("properties"), dict) else {}
        app_name = str(
            props.get("application.name")
            or props.get("node.name")
            or props.get("media.name")
            or "Audio Stream"
        ).strip()
        # Skip internal loopback / EasyEffects plumbing streams
        app_l = app_name.lower()
        if "easyeffects" in app_l or props.get("node.passive") == "true":
            continue

        media_name = str(props.get("media.name") or "").strip()
        if media_name.lower() in (app_l, "playback", "audio stream", "audioipc"):
            media_name = ""

        sid = int(inp.get("index", -1))
        sink_idx = int(inp.get("sink", -1))
        streams.append({
            "id": sid,
            "sinkIndex": sink_idx,
            "sinkName": sink_index_to_name.get(sink_idx, ""),
            "sinkShortName": sink_index_to_short.get(sink_idx, "Unknown"),
            "appName": app_name,
            "mediaName": media_name,
            "binary": str(props.get("application.process.binary") or "").strip(),
            "volume": avg_volume_percent(inp.get("volume")),
            "muted": bool(inp.get("mute", False)),
            "corked": bool(inp.get("corked", False)),
        })

    streams.sort(key=lambda item: (1 if item["corked"] else 0, str(item["appName"]).lower(), int(item["id"])))

    return emit({
        "ok": True,
        "defaultSinkName": default_sink,
        "sinks": sinks,
        "streams": streams,
        "message": "",
    })


def cmd_simple(pactl_args: list[str], ok_msg: str) -> int:
    rc, _, err = run_pactl(pactl_args)
    return emit({
        "ok": rc == 0,
        "message": ok_msg if rc == 0 else (err or "Audio command failed"),
    })


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Per-app PipeWire audio routing helper.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("list")

    p_def = sub.add_parser("set-default")
    p_def.add_argument("sink")

    p_sv = sub.add_parser("sink-volume")
    p_sv.add_argument("sink")
    p_sv.add_argument("percent", type=int)

    p_sm = sub.add_parser("sink-mute")
    p_sm.add_argument("sink")

    p_mv = sub.add_parser("move")
    p_mv.add_argument("stream_id", type=int)
    p_mv.add_argument("sink")

    p_iv = sub.add_parser("stream-volume")
    p_iv.add_argument("stream_id", type=int)
    p_iv.add_argument("percent", type=int)

    p_im = sub.add_parser("stream-mute")
    p_im.add_argument("stream_id", type=int)

    args = parser.parse_args(argv)

    if args.cmd == "list":
        return cmd_list()
    if args.cmd == "set-default":
        return cmd_simple(["set-default-sink", args.sink], "Default output updated")
    if args.cmd == "sink-volume":
        pct = max(0, min(100, args.percent))
        return cmd_simple(["set-sink-volume", args.sink, f"{pct}%"], f"Output volume {pct}%")
    if args.cmd == "sink-mute":
        return cmd_simple(["set-sink-mute", args.sink, "toggle"], "Output mute toggled")
    if args.cmd == "move":
        return cmd_simple(["move-sink-input", str(args.stream_id), args.sink], "App audio routed")
    if args.cmd == "stream-volume":
        pct = max(0, min(150, args.percent))
        return cmd_simple(["set-sink-input-volume", str(args.stream_id), f"{pct}%"], f"App volume {pct}%")
    if args.cmd == "stream-mute":
        return cmd_simple(["set-sink-input-mute", str(args.stream_id), "toggle"], "App mute toggled")
    return 2


if __name__ == "__main__":
    sys.exit(main())
