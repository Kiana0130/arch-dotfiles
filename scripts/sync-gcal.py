#!/usr/bin/env python3
"""
Read-only Google Calendar ICS synchronization helper for arch-dotfiles (Phase 4).

Security & Reliability Guarantees:
- Reads private ICS URL exclusively from:
    ${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url
- Requires strict 0600 permissions on the secret file (no group/other access).
- NEVER prints or writes the private URL to stdout, stderr, logs, or JSON files.
- Writes parsed events atomically to:
    ${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/agenda.json
- Writes sync status & HTTP caching metadata atomically to:
    ${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/gcal-sync-status.json
- NEVER overwrites or deletes an existing valid agenda.json cache on network
  failure, offline mode, HTTP error, 0-byte response, or invalid ICS payload.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import socket
import stat
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any
from zoneinfo import ZoneInfo

try:
    from icalendar import Calendar as ICalendar
except ImportError as exc:
    sys.stderr.write(f"[sync-gcal] Missing required Python package 'icalendar': {exc}\n")
    sys.exit(2)

try:
    from dateutil.rrule import rruleset, rrulestr
except ImportError as exc:
    sys.stderr.write(f"[sync-gcal] Missing required Python package 'python-dateutil': {exc}\n")
    sys.exit(2)


SCHEMA_VERSION = 1
MAX_ICS_BYTES = 20 * 1024 * 1024  # 20 MiB safety cap
DEFAULT_TIMEOUT_SECONDS = 15


def get_xdg_paths() -> tuple[Path, Path, Path]:
    home = Path.home()
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or (home / ".config"))
    data_home = Path(os.environ.get("XDG_DATA_HOME") or (home / ".local" / "share"))
    state_home = Path(os.environ.get("XDG_STATE_HOME") or (home / ".local" / "state"))

    secret_path = config_home / "arch-dotfiles" / "secrets" / "calendar-url"
    agenda_path = data_home / "arch-dotfiles" / "agenda.json"
    status_path = state_home / "arch-dotfiles" / "gcal-sync-status.json"
    return secret_path, agenda_path, status_path


def utc_now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def atomic_write_json(target: Path, payload: dict[str, Any]) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    serialized = json.dumps(payload, indent=2, ensure_ascii=False) + "\n"
    fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", suffix=".tmp", dir=str(target.parent))
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(serialized)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_path, target)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def load_json_safe(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        raw = path.read_text(encoding="utf-8")
        data = json.loads(raw)
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def has_valid_agenda_cache(agenda_path: Path) -> bool:
    data = load_json_safe(agenda_path)
    return data is not None and isinstance(data.get("events"), list)


def redact_secret(text: str, secret_url: str | None) -> str:
    if not text:
        return ""
    out = text
    if secret_url:
        out = out.replace(secret_url, "<redacted-url>")
        parsed = urllib.parse.urlsplit(secret_url)
        if parsed.path and len(parsed.path) > 4:
            out = out.replace(parsed.path, "/<redacted-path>")
        if parsed.query:
            out = out.replace(parsed.query, "<redacted-query>")
    return out


def read_secret_url(secret_path: Path, allow_insecure_local: bool = False) -> tuple[str | None, str, str]:
    """
    Returns (url_or_none, state, message).
    state is 'ok' when URL is valid, 'unconfigured' if missing/empty, or 'error' on permission/format issues.
    """
    if not secret_path.exists():
        return (
            None,
            "unconfigured",
            "Calendar secret not configured (see scripts/calendar-url.example)",
        )

    if not secret_path.is_file():
        return (None, "error", "Calendar secret path is not a regular file")

    st = secret_path.stat()
    if (st.st_mode & 0o077) != 0:
        return (
            None,
            "error",
            "Secret file permissions too open; restrict with chmod 600 on calendar-url",
        )

    raw_lines = secret_path.read_text(encoding="utf-8").splitlines()
    candidate = ""
    for line in raw_lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        candidate = stripped
        break

    if not candidate:
        return (None, "unconfigured", "Calendar secret file is empty")

    parsed = urllib.parse.urlsplit(candidate)
    if parsed.scheme == "https" and parsed.netloc:
        return (candidate, "ok", "")

    if (
        allow_insecure_local
        and parsed.scheme == "http"
        and parsed.hostname in ("127.0.0.1", "localhost")
    ):
        return (candidate, "ok", "")

    return (
        None,
        "error",
        "Calendar URL must use https:// with a valid host",
    )


def resolve_local_tz(tz_name: str | None) -> dt.tzinfo:
    if tz_name:
        return ZoneInfo(tz_name)
    local_tz = dt.datetime.now().astimezone().tzinfo
    return local_tz if local_tz is not None else dt.timezone.utc


def is_date_only(value: Any) -> bool:
    return isinstance(value, dt.date) and not isinstance(value, dt.datetime)


def to_local_datetime(value: Any, local_tz: dt.tzinfo) -> dt.datetime:
    if is_date_only(value):
        return dt.datetime(value.year, value.month, value.day, 0, 0, 0, tzinfo=local_tz)
    if isinstance(value, dt.datetime):
        if value.tzinfo is None:
            return value.replace(tzinfo=local_tz)
        return value.astimezone(local_tz)
    raise ValueError(f"Unsupported date/datetime value: {type(value)!r}")


def to_utc_naive(d: dt.datetime, local_tz: dt.tzinfo) -> dt.datetime:
    if d.tzinfo is None:
        d = d.replace(tzinfo=local_tz)
    return d.astimezone(dt.timezone.utc).replace(tzinfo=None)


def compute_event_duration(component: Any, start_val: Any, all_day: bool, local_tz: dt.tzinfo) -> dt.timedelta:
    dtend_prop = component.get("dtend")
    duration_prop = component.get("duration")

    if dtend_prop is not None:
        end_val = dtend_prop.dt
        if all_day:
            if is_date_only(end_val) and is_date_only(start_val):
                delta = end_val - start_val
                return delta if delta.days >= 1 else dt.timedelta(days=1)
        start_dt = to_local_datetime(start_val, local_tz)
        end_dt = to_local_datetime(end_val, local_tz)
        delta = end_dt - start_dt
        return delta if delta.total_seconds() >= 0 else dt.timedelta(0)

    if duration_prop is not None and isinstance(duration_prop.dt, dt.timedelta):
        return duration_prop.dt if duration_prop.dt.total_seconds() >= 0 else dt.timedelta(0)

    return dt.timedelta(days=1) if all_day else dt.timedelta(0)


def extract_exdates(component: Any, all_day: bool, local_tz: dt.tzinfo) -> set[dt.datetime | dt.date]:
    excluded: set[dt.datetime | dt.date] = set()
    raw = component.get("exdate")
    if raw is None:
        return excluded
    items = raw if isinstance(raw, list) else [raw]
    for prop in items:
        dts = getattr(prop, "dts", None)
        if not dts:
            continue
        for entry in dts:
            val = entry.dt
            if all_day:
                excluded.add(val.date() if isinstance(val, dt.datetime) else val)
            else:
                excluded.add(to_utc_naive(to_local_datetime(val, local_tz), local_tz))
    return excluded


def extract_rdates(component: Any, all_day: bool, local_tz: dt.tzinfo) -> list[dt.datetime]:
    results: list[dt.datetime] = []
    raw = component.get("rdate")
    if raw is None:
        return results
    items = raw if isinstance(raw, list) else [raw]
    for prop in items:
        dts = getattr(prop, "dts", None)
        if not dts:
            continue
        for entry in dts:
            val = entry.dt
            if isinstance(val, tuple):
                val = val[0]
            if all_day:
                d = val.date() if isinstance(val, dt.datetime) else val
                results.append(dt.datetime(d.year, d.month, d.day, 0, 0, 0))
            else:
                results.append(to_utc_naive(to_local_datetime(val, local_tz), local_tz))
    return results


def expand_rrule_occurrences(
    component: Any,
    start_val: Any,
    all_day: bool,
    local_tz: dt.tzinfo,
    window_start_utc_naive: dt.datetime,
    window_end_utc_naive: dt.datetime,
    window_start_date: dt.date,
    window_end_date: dt.date,
    override_keys: set[dt.datetime | dt.date],
) -> list[dt.datetime | dt.date]:
    rrule_prop = component.get("rrule")
    exdates = extract_exdates(component, all_day, local_tz)
    rdates = extract_rdates(component, all_day, local_tz)

    if rrule_prop is None and not rdates:
        return [start_val]

    rset = rruleset()

    if rrule_prop is not None:
        # Normalize UNTIL in rrule string to avoid naive/aware comparison failures in dateutil
        rrule_ics = rrule_prop.to_ical().decode("utf-8", errors="replace")
        if all_day:
            dtstart_naive = dt.datetime(start_val.year, start_val.month, start_val.day, 0, 0, 0)
            # Strip trailing Z on UNTIL for naive date-only series
            fixed_parts = []
            for part in rrule_ics.split(";"):
                if part.upper().startswith("UNTIL="):
                    val = part.split("=", 1)[1].rstrip("Z")
                    if len(val) == 8:
                        val = val + "T235959"
                    fixed_parts.append("UNTIL=" + val)
                else:
                    fixed_parts.append(part)
            rrule_str = ";".join(fixed_parts)
            rule = rrulestr(rrule_str, dtstart=dtstart_naive, ignoretz=True)
            rset.rrule(rule)
        else:
            dtstart_utc = to_utc_naive(to_local_datetime(start_val, local_tz), local_tz)
            # Convert UNTIL to UTC naive if needed
            fixed_parts = []
            for part in rrule_ics.split(";"):
                if part.upper().startswith("UNTIL="):
                    val = part.split("=", 1)[1]
                    if val.endswith("Z"):
                        val = val[:-1]
                    elif len(val) == 8:
                        val = val + "T235959"
                    fixed_parts.append("UNTIL=" + val)
                else:
                    fixed_parts.append(part)
            rrule_str = ";".join(fixed_parts)
            rule = rrulestr(rrule_str, dtstart=dtstart_utc, ignoretz=True)
            rset.rrule(rule)

    for rd in rdates:
        rset.rdate(rd)

    for ex in exdates:
        if all_day and isinstance(ex, dt.date) and not isinstance(ex, dt.datetime):
            rset.exdate(dt.datetime(ex.year, ex.month, ex.day, 0, 0, 0))
        elif isinstance(ex, dt.datetime):
            rset.exdate(ex)

    if all_day:
        w_start = dt.datetime(window_start_date.year, window_start_date.month, window_start_date.day, 0, 0, 0)
        w_end = dt.datetime(window_end_date.year, window_end_date.month, window_end_date.day, 23, 59, 59)
        occs = rset.between(w_start, w_end, inc=True)
        out_dates: list[dt.datetime | dt.date] = []
        for occ in occs:
            d = occ.date()
            if d in override_keys or d in exdates:
                continue
            out_dates.append(d)
        return out_dates

    occs = rset.between(window_start_utc_naive, window_end_utc_naive, inc=True)
    out_dts: list[dt.datetime | dt.date] = []
    for occ in occs:
        if occ in override_keys or occ in exdates:
            continue
        out_dts.append(occ.replace(tzinfo=dt.timezone.utc).astimezone(local_tz))
    return out_dts


def build_event_record(
    uid: str,
    summary: str,
    location: str,
    start_val: dt.datetime | dt.date,
    duration: dt.timedelta,
    all_day: bool,
    recurring: bool,
    local_tz: dt.tzinfo,
    window_start_date: dt.date,
    window_end_date: dt.date,
) -> dict[str, Any] | None:
    if all_day:
        start_d = start_val.date() if isinstance(start_val, dt.datetime) else start_val
        span_days = max(1, duration.days)
        end_d_inclusive = start_d + dt.timedelta(days=span_days - 1)
        if end_d_inclusive < window_start_date or start_d > window_end_date:
            return None
        dates: list[str] = []
        cur = max(start_d, window_start_date)
        last = min(end_d_inclusive, window_end_date)
        while cur <= last:
            dates.append(cur.isoformat())
            cur += dt.timedelta(days=1)
        return {
            "uid": uid,
            "summary": summary,
            "date": start_d.isoformat(),
            "dates": dates,
            "start": start_d.isoformat(),
            "end": (start_d + dt.timedelta(days=span_days)).isoformat(),
            "startTime": "",
            "endTime": "",
            "allDay": True,
            "location": location,
            "recurring": recurring,
        }

    start_dt = to_local_datetime(start_val, local_tz)
    end_dt = start_dt + duration
    start_d = start_dt.date()

    # If a timed event ends exactly at 00:00 of the next day and has >0 duration,
    # keep its last covered calendar date as the previous day.
    if duration.total_seconds() > 0 and end_dt.hour == 0 and end_dt.minute == 0 and end_dt.second == 0:
        end_d_inclusive = (end_dt - dt.timedelta(seconds=1)).date()
    else:
        end_d_inclusive = end_dt.date()

    if end_d_inclusive < window_start_date or start_d > window_end_date:
        return None

    dates = []
    cur = max(start_d, window_start_date)
    last = min(end_d_inclusive, window_end_date)
    while cur <= last:
        dates.append(cur.isoformat())
        cur += dt.timedelta(days=1)

    return {
        "uid": uid,
        "summary": summary,
        "date": start_d.isoformat(),
        "dates": dates,
        "start": start_dt.replace(microsecond=0).isoformat(),
        "end": end_dt.replace(microsecond=0).isoformat(),
        "startTime": start_dt.strftime("%H:%M"),
        "endTime": end_dt.strftime("%H:%M"),
        "allDay": False,
        "location": location,
        "recurring": recurring,
    }


def parse_ics_bytes(
    raw_bytes: bytes,
    local_tz: dt.tzinfo,
    past_days: int,
    future_days: int,
    reference_today: dt.date | None = None,
) -> tuple[str, list[dict[str, Any]]]:
    if not raw_bytes or len(raw_bytes.strip()) == 0:
        raise ValueError("Empty ICS payload (0 bytes)")

    if b"BEGIN:VCALENDAR" not in raw_bytes:
        raise ValueError("Payload is not a valid VCALENDAR ICS document")

    cal = ICalendar.from_ical(raw_bytes)
    if getattr(cal, "name", "") != "VCALENDAR":
        raise ValueError("Root ICS component is not VCALENDAR")

    cal_name = str(cal.get("X-WR-CALNAME") or cal.get("NAME") or "").strip()

    today = reference_today or dt.datetime.now(local_tz).date()
    window_start_date = today - dt.timedelta(days=past_days)
    window_end_date = today + dt.timedelta(days=future_days)
    window_start_utc_naive = to_utc_naive(
        dt.datetime(window_start_date.year, window_start_date.month, window_start_date.day, 0, 0, 0, tzinfo=local_tz),
        local_tz,
    )
    window_end_utc_naive = to_utc_naive(
        dt.datetime(window_end_date.year, window_end_date.month, window_end_date.day, 23, 59, 59, tzinfo=local_tz),
        local_tz,
    )

    vevents = [comp for comp in cal.walk("VEVENT")]

    # First pass: collect RECURRENCE-ID overrides per UID so master RRULE skips overridden slots
    overrides_by_uid: dict[str, set[dt.datetime | dt.date]] = {}
    for comp in vevents:
        rec_id = comp.get("recurrence-id")
        if rec_id is None:
            continue
        uid = str(comp.get("uid") or "").strip()
        if not uid:
            continue
        val = rec_id.dt
        key: dt.datetime | dt.date
        if is_date_only(val):
            key = val
        else:
            key = to_utc_naive(to_local_datetime(val, local_tz), local_tz)
        overrides_by_uid.setdefault(uid, set()).add(key)

    events: list[dict[str, Any]] = []

    for comp in vevents:
        status = str(comp.get("status") or "").strip().upper()
        if status == "CANCELLED":
            continue

        dtstart_prop = comp.get("dtstart")
        if dtstart_prop is None:
            continue
        start_val = dtstart_prop.dt
        all_day = is_date_only(start_val)
        duration = compute_event_duration(comp, start_val, all_day, local_tz)

        uid = str(comp.get("uid") or "").strip() or "no-uid"
        summary = str(comp.get("summary") or "(No title)").strip()
        location = str(comp.get("location") or "").strip()
        is_override = comp.get("recurrence-id") is not None
        has_recurrence = (comp.get("rrule") is not None) or (comp.get("rdate") is not None)

        if has_recurrence and not is_override:
            override_keys = overrides_by_uid.get(uid, set())
            try:
                occurrences = expand_rrule_occurrences(
                    component=comp,
                    start_val=start_val,
                    all_day=all_day,
                    local_tz=local_tz,
                    window_start_utc_naive=window_start_utc_naive,
                    window_end_utc_naive=window_end_utc_naive,
                    window_start_date=window_start_date,
                    window_end_date=window_end_date,
                    override_keys=override_keys,
                )
            except Exception as exc:
                sys.stderr.write(f"[sync-gcal] Skipping malformed RRULE for UID {uid[:24]}: {exc}\n")
                continue

            for idx, occ_start in enumerate(occurrences):
                rec = build_event_record(
                    uid=f"{uid}#{idx}",
                    summary=summary,
                    location=location,
                    start_val=occ_start,
                    duration=duration,
                    all_day=all_day,
                    recurring=True,
                    local_tz=local_tz,
                    window_start_date=window_start_date,
                    window_end_date=window_end_date,
                )
                if rec is not None:
                    events.append(rec)
        else:
            rec = build_event_record(
                uid=uid,
                summary=summary,
                location=location,
                start_val=start_val,
                duration=duration,
                all_day=all_day,
                recurring=is_override,
                local_tz=local_tz,
                window_start_date=window_start_date,
                window_end_date=window_end_date,
            )
            if rec is not None:
                events.append(rec)

    events.sort(key=lambda e: (e["date"], 0 if e["allDay"] else 1, e["startTime"], e["summary"].lower()))
    return cal_name, events


def fetch_ics_http(
    url: str,
    etag: str | None,
    last_modified: str | None,
    use_conditional: bool,
    timeout: int,
) -> tuple[str, bytes | None, str | None, str | None, str]:
    """
    Returns (outcome, body_bytes, new_etag, new_last_modified, message).
    outcome: 'ok' | 'not_modified' | 'offline' | 'error'
    """
    headers = {
        "User-Agent": "arch-dotfiles-gcal-sync/1.0",
        "Accept": "text/calendar, text/plain;q=0.9",
    }
    if use_conditional:
        if etag:
            headers["If-None-Match"] = etag
        if last_modified:
            headers["If-Modified-Since"] = last_modified

    req = urllib.request.Request(url, headers=headers, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            status_code = getattr(resp, "status", 200)
            if status_code == 304:
                return ("not_modified", None, etag, last_modified, "Up to date (304 Not Modified)")
            if status_code != 200:
                return ("error", None, etag, last_modified, f"Unexpected HTTP status {status_code}")

            raw = resp.read(MAX_ICS_BYTES + 1)
            if len(raw) > MAX_ICS_BYTES:
                return ("error", None, etag, last_modified, "ICS payload exceeds safety size limit")
            if len(raw) == 0:
                return ("error", None, etag, last_modified, "Empty response (0 bytes) from calendar server")

            new_etag = resp.headers.get("ETag") or etag
            new_lm = resp.headers.get("Last-Modified") or last_modified
            return ("ok", raw, new_etag, new_lm, "Synced")
    except urllib.error.HTTPError as exc:
        if exc.code == 304:
            return ("not_modified", None, etag, last_modified, "Up to date (304 Not Modified)")
        return ("error", None, etag, last_modified, f"HTTP error {exc.code}")
    except (urllib.error.URLError, TimeoutError, socket.timeout, OSError) as exc:
        reason = getattr(exc, "reason", exc)
        safe_reason = redact_secret(str(reason), url)
        return ("offline", None, etag, last_modified, f"Offline or network unreachable ({safe_reason})")


def write_status(
    status_path: Path,
    state: str,
    message: str,
    prev_status: dict[str, Any] | None,
    *,
    attempt_at: str,
    success_at: str | None = None,
    etag: str | None = None,
    last_modified: str | None = None,
    event_count: int | None = None,
    dry_run: bool = False,
) -> None:
    prev = prev_status or {}
    payload = {
        "schemaVersion": SCHEMA_VERSION,
        "state": state,
        "message": message,
        "lastAttemptAt": attempt_at,
        "lastSuccessAt": success_at if success_at is not None else prev.get("lastSuccessAt", ""),
        "etag": etag if etag is not None else prev.get("etag", ""),
        "lastModified": last_modified if last_modified is not None else prev.get("lastModified", ""),
        "eventCount": event_count if event_count is not None else prev.get("eventCount", 0),
    }
    if not dry_run:
        atomic_write_json(status_path, payload)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Sync read-only Google Calendar ICS feed to local arch-dotfiles agenda cache."
    )
    parser.add_argument("--past-days", type=int, default=60, help="Days in the past to include (default: 60)")
    parser.add_argument("--future-days", type=int, default=180, help="Days in the future to include (default: 180)")
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT_SECONDS, help="HTTP timeout in seconds")
    parser.add_argument("--tz", type=str, default=None, help="Override local IANA timezone (e.g. Asia/Makassar)")
    parser.add_argument("--ics-file", type=Path, default=None, help="Parse a local .ics file instead of HTTP fetch")
    parser.add_argument("--dry-run", action="store_true", help="Validate and parse without writing cache/status files")
    parser.add_argument(
        "--allow-insecure-local",
        action="store_true",
        help="Allow http://localhost or http://127.0.0.1 secret URLs for local testing only",
    )
    args = parser.parse_args(argv)

    secret_path, agenda_path, status_path = get_xdg_paths()
    prev_status = load_json_safe(status_path)
    attempt_at = utc_now_iso()
    local_tz = resolve_local_tz(args.tz)

    secret_url: str | None = None
    new_etag: str | None = prev_status.get("etag") if prev_status else None
    new_lm: str | None = prev_status.get("lastModified") if prev_status else None

    if args.ics_file is not None:
        if not args.ics_file.is_file():
            msg = "Specified local ICS file does not exist"
            write_status(status_path, "error", msg, prev_status, attempt_at=attempt_at, dry_run=args.dry_run)
            sys.stderr.write(f"[sync-gcal] {msg}\n")
            return 1
        raw_bytes = args.ics_file.read_bytes()
        if len(raw_bytes) == 0:
            msg = "Empty ICS file (0 bytes); previous cache preserved"
            write_status(status_path, "error", msg, prev_status, attempt_at=attempt_at, dry_run=args.dry_run)
            sys.stderr.write(f"[sync-gcal] {msg}\n")
            return 1
    else:
        secret_url, secret_state, secret_msg = read_secret_url(
            secret_path, allow_insecure_local=args.allow_insecure_local
        )
        if secret_state != "ok" or not secret_url:
            write_status(status_path, secret_state, secret_msg, prev_status, attempt_at=attempt_at, dry_run=args.dry_run)
            if secret_state == "unconfigured":
                sys.stdout.write(f"[sync-gcal] {secret_msg}\n")
                return 0
            sys.stderr.write(f"[sync-gcal] {secret_msg}\n")
            return 1

        use_conditional = has_valid_agenda_cache(agenda_path)
        outcome, fetched_bytes, new_etag, new_lm, fetch_msg = fetch_ics_http(
            url=secret_url,
            etag=new_etag,
            last_modified=new_lm,
            use_conditional=use_conditional,
            timeout=args.timeout,
        )

        if outcome == "not_modified":
            write_status(
                status_path,
                "ok",
                fetch_msg,
                prev_status,
                attempt_at=attempt_at,
                success_at=attempt_at,
                etag=new_etag,
                last_modified=new_lm,
                dry_run=args.dry_run,
            )
            sys.stdout.write(f"[sync-gcal] {fetch_msg}\n")
            return 0

        if outcome != "ok" or fetched_bytes is None:
            # IMPORTANT: agenda.json is NEVER touched or overwritten on error/offline
            safe_msg = redact_secret(fetch_msg, secret_url)
            write_status(
                status_path,
                outcome,
                f"{safe_msg}; previous cache preserved",
                prev_status,
                attempt_at=attempt_at,
                dry_run=args.dry_run,
            )
            sys.stderr.write(f"[sync-gcal] {safe_msg}\n")
            return 1

        raw_bytes = fetched_bytes

    try:
        cal_name, events = parse_ics_bytes(
            raw_bytes=raw_bytes,
            local_tz=local_tz,
            past_days=args.past_days,
            future_days=args.future_days,
        )
    except Exception as exc:
        safe_err = redact_secret(str(exc), secret_url)
        msg = f"Invalid ICS response ({safe_err}); previous cache preserved"
        write_status(status_path, "error", msg, prev_status, attempt_at=attempt_at, dry_run=args.dry_run)
        sys.stderr.write(f"[sync-gcal] {msg}\n")
        return 1

    agenda_payload = {
        "schemaVersion": SCHEMA_VERSION,
        "generatedAt": attempt_at,
        "timezone": str(local_tz),
        "calendarName": cal_name,
        "window": {
            "pastDays": args.past_days,
            "futureDays": args.future_days,
        },
        "events": events,
    }

    if not args.dry_run:
        atomic_write_json(agenda_path, agenda_payload)

    ok_msg = f"Synced ({len(events)} event{'s' if len(events) != 1 else ''})"
    write_status(
        status_path,
        "ok",
        ok_msg,
        prev_status,
        attempt_at=attempt_at,
        success_at=attempt_at,
        etag=new_etag,
        last_modified=new_lm,
        event_count=len(events),
        dry_run=args.dry_run,
    )
    sys.stdout.write(f"[sync-gcal] {ok_msg}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
