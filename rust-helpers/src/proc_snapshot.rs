use crate::json::quote;
use std::collections::HashMap;
use std::fs;
use std::io::{self, Write};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::Duration;

const PROTECTED_NAMES: &[&str] = &[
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
];

const SC_PAGESIZE: i32 = 30;
const SIGINT: i32 = 2;
const SIGTERM: i32 = 15;

extern "C" {
    fn sysconf(name: i32) -> i64;
    fn getuid() -> u32;
    fn getppid() -> i32;
    fn signal(sig: i32, handler: extern "C" fn(i32)) -> usize;
}

static STOP_REQUESTED: AtomicBool = AtomicBool::new(false);

extern "C" fn handle_stop(_sig: i32) {
    STOP_REQUESTED.store(true, Ordering::SeqCst);
}

struct ProcSample {
    comm: String,
    cpu_jiffies: u64,
    starttime: u64,
    rss_kb: u64,
    uid: u32,
}

struct ProcRow {
    pid: i32,
    name: String,
    starttime: u64,
    cpu_percent: f64,
    rss_mb: f64,
    protected: bool,
}

fn page_size_kb() -> u64 {
    let ps = unsafe { sysconf(SC_PAGESIZE) };
    if ps > 0 {
        (ps as u64) / 1024
    } else {
        4
    }
}

fn read_cpu_totals() -> (u64, u64) {
    let Ok(raw) = fs::read_to_string("/proc/stat") else {
        return (0, 0);
    };
    let Some(first) = raw.lines().next() else {
        return (0, 0);
    };
    let mut parts = first.split_whitespace();
    if parts.next() != Some("cpu") {
        return (0, 0);
    }
    let vals: Vec<u64> = parts.filter_map(|p| p.parse::<u64>().ok()).collect();
    if vals.len() < 4 {
        return (0, 0);
    }
    let idle = vals[3] + vals.get(4).copied().unwrap_or(0);
    let total: u64 = vals.iter().sum();
    (total, idle)
}

fn read_mem_info() -> (u64, u64) {
    let Ok(raw) = fs::read_to_string("/proc/meminfo") else {
        return (0, 0);
    };
    let mut total = 0u64;
    let mut avail = 0u64;
    for line in raw.lines() {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total = rest
                .split_whitespace()
                .next()
                .and_then(|s| s.parse().ok())
                .unwrap_or(0);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail = rest
                .split_whitespace()
                .next()
                .and_then(|s| s.parse().ok())
                .unwrap_or(0);
        }
        if total > 0 && avail > 0 {
            break;
        }
    }
    (total, total.saturating_sub(avail))
}

fn parse_proc_stat(pid: i32) -> Option<(String, u64, u64, u64)> {
    let raw = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    let lparen = raw.find('(')?;
    let rparen = raw.rfind(')')?;
    if rparen <= lparen || rparen + 2 > raw.len() {
        return None;
    }
    let comm = raw[lparen + 1..rparen].to_string();
    let mut fields = raw[rparen + 2..].split_whitespace();
    // fields[0] = state (field 3); utime = idx 11; stime = idx 12; starttime = idx 19; rss = idx 21
    let mut utime = 0u64;
    let mut stime = 0u64;
    let mut starttime = 0u64;
    let mut rss_pages = 0i64;
    for idx in 0..=21 {
        let tok = fields.next()?;
        match idx {
            11 => utime = tok.parse().ok()?,
            12 => stime = tok.parse().ok()?,
            19 => starttime = tok.parse().ok()?,
            21 => rss_pages = tok.parse().ok()?,
            _ => {}
        }
    }
    Some((
        comm,
        utime.saturating_add(stime),
        starttime,
        rss_pages.max(0) as u64,
    ))
}

fn read_proc_uid(pid: i32) -> Option<u32> {
    let raw = fs::read_to_string(format!("/proc/{pid}/status")).ok()?;
    for line in raw.lines() {
        if let Some(rest) = line.strip_prefix("Uid:") {
            return rest.split_whitespace().next()?.parse().ok();
        }
    }
    None
}

fn sample_raw_procs(page_kb: u64) -> HashMap<i32, ProcSample> {
    let mut out = HashMap::with_capacity(256);
    let Ok(rd) = fs::read_dir("/proc") else {
        return out;
    };
    for entry in rd.flatten() {
        let name = entry.file_name();
        let Some(s) = name.to_str() else {
            continue;
        };
        if !s.bytes().all(|b| b.is_ascii_digit()) {
            continue;
        }
        let Ok(pid) = s.parse::<i32>() else {
            continue;
        };
        let Some((comm, cpu_jiffies, starttime, rss_pages)) = parse_proc_stat(pid) else {
            continue;
        };
        let Some(uid) = read_proc_uid(pid) else {
            continue;
        };
        out.insert(
            pid,
            ProcSample {
                comm,
                cpu_jiffies,
                starttime,
                rss_kb: rss_pages.saturating_mul(page_kb),
                uid,
            },
        );
    }
    out
}

fn round1(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

fn format_snapshot(
    prev_total: u64,
    prev_idle: u64,
    prev_procs: &HashMap<i32, ProcSample>,
    cur_total: u64,
    cur_idle: u64,
    cur_procs: &HashMap<i32, ProcSample>,
    limit: usize,
    my_uid: u32,
    my_pid: i32,
    my_ppid: i32,
) -> String {
    let delta_total = cur_total.saturating_sub(prev_total).max(1) as f64;
    let delta_idle = cur_idle.saturating_sub(prev_idle) as f64;
    let sys_cpu_pct = round1(((1.0 - (delta_idle / delta_total)) * 100.0).clamp(0.0, 100.0));

    let (mem_total_kb, mem_used_kb) = read_mem_info();
    let mem_pct = if mem_total_kb > 0 {
        round1((mem_used_kb as f64) * 100.0 / (mem_total_kb as f64))
    } else {
        0.0
    };

    let mut rows: Vec<ProcRow> = Vec::with_capacity(cur_procs.len());
    for (&pid, cur) in cur_procs {
        let cpu_pct = match prev_procs.get(&pid) {
            Some(prev) if prev.starttime == cur.starttime => {
                let dp = cur.cpu_jiffies.saturating_sub(prev.cpu_jiffies) as f64;
                round1(((dp * 100.0) / delta_total).min(100.0))
            }
            _ => 0.0,
        };

        let lower = cur.comm.to_lowercase();
        let is_protected = pid <= 1
            || pid == my_pid
            || pid == my_ppid
            || cur.uid != my_uid
            || PROTECTED_NAMES.contains(&lower.as_str());

        rows.push(ProcRow {
            pid,
            name: cur.comm.clone(),
            starttime: cur.starttime,
            cpu_percent: cpu_pct,
            rss_mb: round1((cur.rss_kb as f64) / 1024.0),
            protected: is_protected,
        });
    }

    rows.sort_by(|a, b| {
        b.cpu_percent
            .total_cmp(&a.cpu_percent)
            .then_with(|| b.rss_mb.total_cmp(&a.rss_mb))
    });

    let mut out = String::with_capacity(4096);
    out.push_str(&format!(
        "{{\"systemCpuPercent\":{:.1},\"memUsedMb\":{:.1},\"memTotalMb\":{:.1},\"memPercent\":{:.1},\"processCount\":{},\"processes\":[",
        sys_cpu_pct,
        round1((mem_used_kb as f64) / 1024.0),
        round1((mem_total_kb as f64) / 1024.0),
        mem_pct,
        cur_procs.len()
    ));

    for (idx, r) in rows.iter().take(limit).enumerate() {
        if idx > 0 {
            out.push(',');
        }
        out.push_str(&format!(
            "{{\"pid\":{},\"name\":{},\"startTime\":\"{}\",\"cpuPercent\":{:.1},\"rssMb\":{:.1},\"protected\":{}}}",
            r.pid,
            quote(&r.name),
            r.starttime,
            r.cpu_percent,
            r.rss_mb,
            if r.protected { "true" } else { "false" }
        ));
    }
    out.push_str("]}\n");
    out
}

pub fn run(args: &[String]) -> i32 {
    let mut stream = false;
    let mut once = false;
    let mut interval = 2.0f64;
    let mut limit = 25usize;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--stream" => stream = true,
            "--once" => once = true,
            "--interval" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    if let Ok(f) = v.parse::<f64>() {
                        if f.is_finite() {
                            interval = f.max(2.0);
                        }
                    }
                }
            }
            "--limit" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    if let Ok(n) = v.parse::<isize>() {
                        limit = n.clamp(5, 100) as usize;
                    }
                }
            }
            _ => {}
        }
        i += 1;
    }

    STOP_REQUESTED.store(false, Ordering::SeqCst);
    unsafe {
        signal(SIGTERM, handle_stop);
        signal(SIGINT, handle_stop);
    }

    let page_kb = page_size_kb();
    let my_uid = unsafe { getuid() };
    let my_pid = std::process::id() as i32;
    let my_ppid = unsafe { getppid() };

    let (mut prev_total, mut prev_idle) = read_cpu_totals();
    let mut prev_procs = sample_raw_procs(page_kb);

    let mut stdout = io::stdout().lock();

    if once || !stream {
        thread::sleep(Duration::from_millis(250));
        let (cur_total, cur_idle) = read_cpu_totals();
        let cur_procs = sample_raw_procs(page_kb);
        let line = format_snapshot(
            prev_total,
            prev_idle,
            &prev_procs,
            cur_total,
            cur_idle,
            &cur_procs,
            limit,
            my_uid,
            my_pid,
            my_ppid,
        );
        let _ = stdout.write_all(line.as_bytes());
        let _ = stdout.flush();
        return 0;
    }

    // Immediate warm-up delta (0.3s) so UI populates quickly when opened, then >=2.0s cadence
    thread::sleep(Duration::from_millis(300));
    while !STOP_REQUESTED.load(Ordering::SeqCst) {
        let (cur_total, cur_idle) = read_cpu_totals();
        let cur_procs = sample_raw_procs(page_kb);
        let line = format_snapshot(
            prev_total,
            prev_idle,
            &prev_procs,
            cur_total,
            cur_idle,
            &cur_procs,
            limit,
            my_uid,
            my_pid,
            my_ppid,
        );
        if stdout.write_all(line.as_bytes()).is_err() || stdout.flush().is_err() {
            break;
        }
        prev_total = cur_total;
        prev_idle = cur_idle;
        prev_procs = cur_procs;

        let mut slept = 0.0f64;
        while !STOP_REQUESTED.load(Ordering::SeqCst) && slept < interval {
            let step = (interval - slept).min(0.2);
            thread::sleep(Duration::from_secs_f64(step));
            slept += step;
        }
    }

    0
}
