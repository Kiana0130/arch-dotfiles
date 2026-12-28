use crate::json::{parse, quote};
use std::collections::{BTreeMap, HashSet};
use std::env;
use std::fs;
use std::io::{self, Write};
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

const IMAGE_EXTS: &[&str] = &["png", "jpg", "jpeg", "webp", "avif"];
const MAX_WALLPAPERS: usize = 120;

struct WallpaperItem {
    name: String,
    path: String,
    size_bytes: u64,
    source: &'static str,
}

fn home_dir() -> PathBuf {
    env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/"))
}

fn expand_tilde(raw: &str, home: &Path) -> PathBuf {
    if raw == "~" {
        home.to_path_buf()
    } else if let Some(rest) = raw.strip_prefix("~/") {
        home.join(rest)
    } else {
        PathBuf::from(raw)
    }
}

fn is_executable(path: &Path) -> bool {
    match fs::metadata(path) {
        Ok(m) => m.is_file() && (m.permissions().mode() & 0o111) != 0,
        Err(_) => false,
    }
}

fn which(bin: &str) -> bool {
    let Some(path_var) = env::var_os("PATH") else {
        return false;
    };
    for dir in env::split_paths(&path_var) {
        if is_executable(&dir.join(bin)) {
            return true;
        }
    }
    false
}

fn detect_single_backend() -> &'static str {
    if which("awww") {
        "awww"
    } else if which("hyprpaper") {
        "hyprpaper"
    } else {
        "none"
    }
}

fn resolve_repo_root(explicit: Option<PathBuf>) -> PathBuf {
    if let Some(p) = explicit {
        return p;
    }
    if let Ok(exe) = env::current_exe() {
        let mut cur = exe.parent();
        while let Some(dir) = cur {
            if dir.join("scripts").join("set-wallpaper.sh").is_file() {
                return dir.to_path_buf();
            }
            cur = dir.parent();
        }
    }
    home_dir().join("arch-dotfiles")
}

fn resolve_wallpaper_dir(explicit: Option<&str>, home: &Path) -> PathBuf {
    if let Some(dir) = explicit {
        return expand_tilde(dir, home);
    }

    let config_home = env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".config"));

    let cfg_file = config_home.join("arch-dotfiles").join("wallpapers.json");
    if let Ok(raw) = fs::read_to_string(&cfg_file) {
        if let Ok(val) = parse(&raw) {
            if let Some(dir) = val
                .as_object()
                .and_then(|m| m.get("directory"))
                .and_then(|v| v.as_str())
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                return expand_tilde(dir, home);
            }
        }
    }

    for candidate in [
        home.join("Pictures").join("Wallpapers"),
        home.join("Pictures").join("wallpapers"),
        home.join("Pictures"),
    ] {
        if candidate.is_dir() {
            return candidate;
        }
    }

    home.join("Pictures").join("Wallpapers")
}

fn read_selected_state(home: &Path) -> (String, BTreeMap<String, String>) {
    let state_home = env::var("XDG_STATE_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".local").join("state"));

    let sel_file = state_home
        .join("arch-dotfiles")
        .join("selected-wallpaper.json");

    let Ok(raw) = fs::read_to_string(&sel_file) else {
        return (String::new(), BTreeMap::new());
    };
    let Ok(val) = parse(&raw) else {
        return (String::new(), BTreeMap::new());
    };
    let Some(obj) = val.as_object() else {
        return (String::new(), BTreeMap::new());
    };

    let path = obj
        .get("path")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();

    let mut monitors = BTreeMap::new();
    if let Some(mon_map) = obj.get("monitors").and_then(|v| v.as_object()) {
        for (k, v) in mon_map {
            if let Some(vs) = v.as_str() {
                let kt = k.trim();
                let vt = vs.trim();
                if !kt.is_empty() && !vt.is_empty() {
                    monitors.insert(kt.to_string(), vt.to_string());
                }
            }
        }
    }

    (path, monitors)
}

fn scan_dir(
    target_dir: &Path,
    source_kind: &'static str,
    seen_realpaths: &mut HashSet<String>,
) -> Vec<WallpaperItem> {
    if !target_dir.is_dir() {
        return Vec::new();
    }
    let Ok(rd) = fs::read_dir(target_dir) else {
        return Vec::new();
    };

    let mut entries: Vec<(u128, PathBuf, u64)> = Vec::new();
    for entry in rd.flatten() {
        let p = entry.path();
        let Ok(meta) = fs::metadata(&p) else {
            continue;
        };
        if !meta.is_file() {
            continue;
        }
        let ext_ok = p
            .extension()
            .and_then(|e| e.to_str())
            .map(|e| {
                let low = e.to_lowercase();
                IMAGE_EXTS.contains(&low.as_str())
            })
            .unwrap_or(false);
        if !ext_ok {
            continue;
        }
        let mtime_ns = meta
            .modified()
            .ok()
            .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
            .map(|d| d.as_nanos())
            .unwrap_or(0);
        entries.push((mtime_ns, p, meta.len()));
    }

    entries.sort_by(|a, b| b.0.cmp(&a.0));

    let mut found = Vec::new();
    for (_, path_obj, size_bytes) in entries {
        let real = fs::canonicalize(&path_obj)
            .unwrap_or_else(|_| path_obj.clone())
            .to_string_lossy()
            .into_owned();
        if !seen_realpaths.insert(real.clone()) {
            continue;
        }
        let name = path_obj
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        found.push(WallpaperItem {
            name,
            path: real,
            size_bytes,
            source: source_kind,
        });
    }
    found
}

pub fn run(args: &[String]) -> i32 {
    let mut explicit_dir: Option<String> = None;
    let mut explicit_repo: Option<PathBuf> = None;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--dir" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    explicit_dir = Some(v.clone());
                }
            }
            "--repo-root" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    explicit_repo = Some(PathBuf::from(v));
                }
            }
            _ => {}
        }
        i += 1;
    }

    let home = home_dir();
    let repo_root = resolve_repo_root(explicit_repo);
    let phase6_script = repo_root.join("scripts").join("set-wallpaper.sh");
    let bundled_dir = repo_root.join("quickshell").join("assets").join("cozy-retro");
    let wp_dir = resolve_wallpaper_dir(explicit_dir.as_deref(), &home);

    let mut seen_realpaths = HashSet::new();
    let mut items = scan_dir(&bundled_dir, "bundled", &mut seen_realpaths);
    items.extend(scan_dir(&wp_dir, "user", &mut seen_realpaths));
    items.truncate(MAX_WALLPAPERS);

    let (selected_path, monitor_assignments) = read_selected_state(&home);
    let exists = wp_dir.is_dir() || bundled_dir.is_dir();
    let phase6_ready = is_executable(&phase6_script);
    let backend = detect_single_backend();

    let mut out = String::with_capacity(1024);
    out.push_str("{\"directory\":");
    out.push_str(&quote(&wp_dir.to_string_lossy()));
    out.push_str(",\"bundledDirectory\":");
    out.push_str(&quote(&bundled_dir.to_string_lossy()));
    out.push_str(",\"exists\":");
    out.push_str(if exists { "true" } else { "false" });
    out.push_str(",\"phase6ScriptReady\":");
    out.push_str(if phase6_ready { "true" } else { "false" });
    out.push_str(",\"phase6ScriptPath\":");
    out.push_str(&quote(&phase6_script.to_string_lossy()));
    out.push_str(",\"detectedBackend\":");
    out.push_str(&quote(backend));
    out.push_str(",\"selectedPath\":");
    out.push_str(&quote(&selected_path));
    out.push_str(",\"monitorAssignments\":{");
    for (idx, (k, v)) in monitor_assignments.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        out.push_str(&quote(k));
        out.push(':');
        out.push_str(&quote(v));
    }
    out.push_str("},\"wallpapers\":[");
    for (idx, w) in items.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        out.push_str("{\"name\":");
        out.push_str(&quote(&w.name));
        out.push_str(",\"path\":");
        out.push_str(&quote(&w.path));
        out.push_str(&format!(",\"sizeBytes\":{}", w.size_bytes));
        out.push_str(",\"source\":");
        out.push_str(&quote(w.source));
        out.push('}');
    }
    out.push_str("]}\n");

    let _ = io::stdout().write_all(out.as_bytes());
    0
}
