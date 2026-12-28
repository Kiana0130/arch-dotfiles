use crate::json::quote;
use std::fs;
use std::io::{self, Write};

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

const SIGKILL: i32 = 9;
const SIGTERM: i32 = 15;
const EPERM: i32 = 1;
const ESRCH: i32 = 3;

extern "C" {
    fn getuid() -> u32;
    fn getppid() -> i32;
    fn kill(pid: i32, sig: i32) -> i32;
}

fn emit(ok: bool, message: &str) -> i32 {
    let line = format!(
        "{{\"ok\":{},\"message\":{}}}\n",
        if ok { "true" } else { "false" },
        quote(message)
    );
    let _ = io::stdout().write_all(line.as_bytes());
    if ok {
        0
    } else {
        1
    }
}

fn read_stat_identity(pid: i32) -> Option<(String, String)> {
    let raw = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    let lparen = raw.find('(')?;
    let rparen = raw.rfind(')')?;
    if rparen <= lparen || rparen + 2 > raw.len() {
        return None;
    }
    let comm = raw[lparen + 1..rparen].to_string();
    let starttime = raw[rparen + 2..].split_whitespace().nth(19)?.to_string();
    Some((comm, starttime))
}

fn read_uid(pid: i32) -> Option<u32> {
    let raw = fs::read_to_string(format!("/proc/{pid}/status")).ok()?;
    for line in raw.lines() {
        if let Some(rest) = line.strip_prefix("Uid:") {
            return rest.split_whitespace().next()?.parse().ok();
        }
    }
    None
}

pub fn run(args: &[String]) -> i32 {
    let mut pid: Option<i32> = None;
    let mut starttime: Option<String> = None;
    let mut sig_name = String::from("TERM");

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--pid" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    pid = v.parse::<i32>().ok();
                }
            }
            "--starttime" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    starttime = Some(v.clone());
                }
            }
            "--signal" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    if v == "TERM" || v == "KILL" {
                        sig_name = v.clone();
                    } else {
                        return emit(false, &format!("Invalid signal: {v}"));
                    }
                }
            }
            _ => {}
        }
        i += 1;
    }

    let (Some(pid), Some(expected_start)) = (pid, starttime) else {
        return emit(false, "Missing required --pid or --starttime argument");
    };

    let my_pid = std::process::id() as i32;
    let my_ppid = unsafe { getppid() };
    if pid <= 1 || pid == my_pid || pid == my_ppid {
        return emit(false, &format!("Refused: PID {pid} is protected"));
    }

    let Some(uid) = read_uid(pid) else {
        return emit(false, &format!("Process {pid} no longer exists"));
    };
    if uid != unsafe { getuid() } {
        return emit(
            false,
            &format!("Refused: PID {pid} is not owned by current user"),
        );
    }

    let Some((comm, actual_start)) = read_stat_identity(pid) else {
        return emit(false, &format!("Process {pid} exited before signaling"));
    };

    let lower = comm.to_lowercase();
    if PROTECTED_NAMES.contains(&lower.as_str()) {
        return emit(
            false,
            &format!("Refused: '{comm}' is a protected desktop/system process"),
        );
    }

    if actual_start != expected_start {
        return emit(
            false,
            &format!("Refused: PID {pid} start time changed (PID reused)"),
        );
    }

    let sig = if sig_name == "KILL" { SIGKILL } else { SIGTERM };
    let rc = unsafe { kill(pid, sig) };
    if rc != 0 {
        let errno = io::Error::last_os_error().raw_os_error().unwrap_or(0);
        return match errno {
            ESRCH => emit(false, &format!("Process {pid} already exited")),
            EPERM => emit(false, &format!("Permission denied signaling PID {pid}")),
            _ => emit(
                false,
                &format!("Failed signaling PID {pid} (errno {errno})"),
            ),
        };
    }

    emit(true, &format!("Sent SIG{sig_name} to {comm} ({pid})"))
}
