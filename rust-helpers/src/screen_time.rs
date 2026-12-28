use crate::json::{parse, quote};
use std::collections::HashMap;
use std::env;
use std::fs;
use std::io::{self, Write};
use std::path::{Path, PathBuf};

const WEEKDAYS: [&str; 7] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

#[repr(C)]
struct Tm {
    tm_sec: i32,
    tm_min: i32,
    tm_hour: i32,
    tm_mday: i32,
    tm_mon: i32,
    tm_year: i32,
    tm_wday: i32,
    tm_yday: i32,
    tm_isdst: i32,
    tm_gmtoff: i64,
    tm_zone: *const i8,
}

extern "C" {
    fn time(t: *mut i64) -> i64;
    fn localtime_r(timep: *const i64, result: *mut Tm) -> *mut Tm;
}

#[derive(Copy, Clone, PartialEq, Eq)]
struct Date {
    y: i32,
    m: u32,
    d: u32,
}

impl Date {
    fn today_local() -> Self {
        let mut now: i64 = 0;
        let mut tm = Tm {
            tm_sec: 0,
            tm_min: 0,
            tm_hour: 0,
            tm_mday: 1,
            tm_mon: 0,
            tm_year: 70,
            tm_wday: 4,
            tm_yday: 0,
            tm_isdst: 0,
            tm_gmtoff: 0,
            tm_zone: std::ptr::null(),
        };
        unsafe {
            time(&mut now);
            localtime_r(&now, &mut tm);
        }
        Self {
            y: tm.tm_year + 1900,
            m: (tm.tm_mon + 1) as u32,
            d: tm.tm_mday as u32,
        }
    }

    fn parse_iso(s: &str) -> Option<Self> {
        let mut parts = s.trim().split('-');
        let y: i32 = parts.next()?.parse().ok()?;
        let m: u32 = parts.next()?.parse().ok()?;
        let d: u32 = parts.next()?.parse().ok()?;
        if parts.next().is_some() || !(1..=12).contains(&m) || !(1..=31).contains(&d) {
            return None;
        }
        // Round-trip check validates exact days-in-month (including leap years).
        let candidate = Self { y, m, d };
        let rt = Self::from_days(candidate.to_days());
        if rt == candidate {
            Some(candidate)
        } else {
            None
        }
    }

    /// Howard Hinnant's civil-to-days algorithm (days since 1970-01-01).
    fn to_days(self) -> i64 {
        let y = self.y as i64 - if self.m <= 2 { 1 } else { 0 };
        let era = if y >= 0 { y } else { y - 399 } / 400;
        let yoe = (y - era * 400) as u64;
        let m = self.m as u64;
        let d = self.d as u64;
        let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        era * 146097 + (doe as i64) - 719468
    }

    fn from_days(z: i64) -> Self {
        let z = z + 719468;
        let era = if z >= 0 { z } else { z - 146096 } / 146097;
        let doe = (z - era * 146097) as u64;
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
        let y = (yoe as i64) + era * 400;
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
        let mp = (5 * doy + 2) / 153;
        let d = doy - (153 * mp + 2) / 5 + 1;
        let m = if mp < 10 { mp + 3 } else { mp - 9 };
        let y = y + if m <= 2 { 1 } else { 0 };
        Self {
            y: y as i32,
            m: m as u32,
            d: d as u32,
        }
    }

    fn sub_days(self, offset: i64) -> Self {
        Self::from_days(self.to_days() - offset)
    }

    /// 0 = Mon .. 6 = Sun (1970-01-01 was Thursday -> index 3).
    fn weekday(self) -> usize {
        (self.to_days() + 3).rem_euclid(7) as usize
    }

    fn iso(self) -> String {
        format!("{:04}-{:02}-{:02}", self.y, self.m, self.d)
    }
}

fn read_day(st_dir: &Path, date_key: &str) -> (i64, HashMap<String, i64>) {
    let path = st_dir.join(format!("{date_key}.json"));
    let Ok(raw) = fs::read_to_string(&path) else {
        return (0, HashMap::new());
    };
    let Ok(val) = parse(&raw) else {
        return (0, HashMap::new());
    };
    let Some(apps_obj) = val
        .as_object()
        .and_then(|o| o.get("apps"))
        .and_then(|v| v.as_object())
    else {
        return (0, HashMap::new());
    };

    let mut apps = HashMap::new();
    let mut total = 0i64;
    for (cls, raw_val) in apps_obj {
        let key = cls.trim();
        if key.is_empty() {
            continue;
        }
        let Some(num) = raw_val.as_f64() else {
            continue;
        };
        if !num.is_finite() {
            continue;
        }
        let sec = num.round() as i64;
        if sec > 0 {
            apps.insert(key.to_string(), sec);
            total += sec;
        }
    }
    (total, apps)
}

pub fn run(args: &[String]) -> i32 {
    let mut date_arg = String::new();
    let mut days: i64 = 7;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--date" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    date_arg = v.clone();
                }
            }
            "--days" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    if let Ok(n) = v.parse::<i64>() {
                        days = n.clamp(1, 14);
                    }
                }
            }
            _ => {}
        }
        i += 1;
    }

    let today = Date::today_local();
    let selected = if date_arg.is_empty() {
        today
    } else {
        Date::parse_iso(&date_arg).unwrap_or(today)
    };

    let home = env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/"));
    let data_home = env::var("XDG_DATA_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".local").join("share"));
    let st_dir = data_home.join("arch-dotfiles").join("screen-time");

    let sel_key = selected.iso();
    let prev_key = selected.sub_days(1).iso();
    let (sel_total, sel_apps_map) = read_day(&st_dir, &sel_key);
    let (prev_total, _) = read_day(&st_dir, &prev_key);

    let mut entries: Vec<(String, i64)> = sel_apps_map.into_iter().collect();
    entries.sort_by(|a, b| b.1.cmp(&a.1));

    let mut out = String::with_capacity(1024);
    out.push_str("{\"selectedDate\":");
    out.push_str(&quote(&sel_key));
    out.push_str(",\"todayDate\":");
    out.push_str(&quote(&today.iso()));
    out.push_str(&format!(
        ",\"selectedTotalSeconds\":{},\"prevDayTotalSeconds\":{},\"deltaVsPrevSeconds\":{},\"entries\":[",
        sel_total,
        prev_total,
        sel_total - prev_total
    ));

    for (idx, (app_class, secs)) in entries.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        let ratio = if sel_total > 0 {
            (*secs as f64) / (sel_total as f64)
        } else {
            0.0
        };
        out.push_str("{\"appClass\":");
        out.push_str(&quote(app_class));
        out.push_str(&format!(",\"seconds\":{},\"ratio\":{}}}", secs, ratio));
    }

    out.push_str("],\"weekly\":[");
    for idx in 0..days {
        if idx > 0 {
            out.push(',');
        }
        let offset = days - 1 - idx;
        let d = selected.sub_days(offset);
        let dk = d.iso();
        let (total, _) = read_day(&st_dir, &dk);
        out.push_str("{\"date\":");
        out.push_str(&quote(&dk));
        out.push_str(",\"dayLabel\":");
        out.push_str(&quote(WEEKDAYS[d.weekday()]));
        out.push_str(&format!(
            ",\"dayNum\":{},\"totalSeconds\":{},\"isSelected\":{},\"isToday\":{}}}",
            d.d,
            total,
            if d == selected { "true" } else { "false" },
            if d == today { "true" } else { "false" }
        ));
    }
    out.push_str("]}\n");

    let _ = io::stdout().write_all(out.as_bytes());
    0
}
