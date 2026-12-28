use crate::json::quote;
use std::collections::HashSet;
use std::env;
use std::fs;
use std::io::{self, Write};
use std::path::{Path, PathBuf};

const SKIP_DIRS: &[&str] = &[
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
];

const DEFAULT_SUBDIRS: &[&str] = &["Documents", "Downloads", "Projects", "Desktop", "Pictures"];

struct MatchEntry {
    name: String,
    path: String,
    rel_path: String,
    kind: &'static str,
}

fn home_dir() -> PathBuf {
    env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/"))
}

fn default_roots(home: &Path) -> Vec<PathBuf> {
    let mut roots = Vec::new();
    for sub in DEFAULT_SUBDIRS {
        let candidate = home.join(sub);
        if candidate.is_dir() {
            roots.push(candidate);
        }
    }
    roots
}

fn make_rel_path(full: &Path, home: &Path) -> String {
    match full.strip_prefix(home) {
        Ok(rel) => rel.to_string_lossy().into_owned(),
        Err(_) => full.to_string_lossy().into_owned(),
    }
}

fn is_skip_dir(name: &str) -> bool {
    name.starts_with('.') || SKIP_DIRS.contains(&name)
}

fn walk_dir(
    dir: &Path,
    depth: usize,
    max_depth: usize,
    needle: &str,
    home: &Path,
    max_results: usize,
    seen: &mut HashSet<String>,
    results: &mut Vec<MatchEntry>,
) {
    if results.len() >= max_results {
        return;
    }

    let Ok(rd) = fs::read_dir(dir) else {
        return;
    };

    let mut subdirs: Vec<(String, PathBuf)> = Vec::new();
    let mut files: Vec<(String, PathBuf)> = Vec::new();

    for entry in rd.flatten() {
        let Ok(ft) = entry.file_type() else {
            continue;
        };
        let fname = entry.file_name().to_string_lossy().into_owned();
        if ft.is_dir() {
            if depth < max_depth && !is_skip_dir(&fname) {
                subdirs.push((fname, entry.path()));
            }
        } else if !fname.starts_with('.') {
            files.push((fname, entry.path()));
        }
    }

    subdirs.sort_by(|a, b| a.0.cmp(&b.0));
    files.sort_by(|a, b| a.0.cmp(&b.0));

    for (dname, dpath) in &subdirs {
        if dname.to_lowercase().contains(needle) {
            let full = dpath.to_string_lossy().into_owned();
            if seen.insert(full.clone()) {
                results.push(MatchEntry {
                    name: dname.clone(),
                    rel_path: make_rel_path(dpath, home),
                    path: full,
                    kind: "dir",
                });
                if results.len() >= max_results {
                    return;
                }
            }
        }
    }

    for (fname, fpath) in &files {
        if fname.to_lowercase().contains(needle) {
            let full = fpath.to_string_lossy().into_owned();
            if seen.insert(full.clone()) {
                results.push(MatchEntry {
                    name: fname.clone(),
                    rel_path: make_rel_path(fpath, home),
                    path: full,
                    kind: "file",
                });
                if results.len() >= max_results {
                    return;
                }
            }
        }
    }

    for (_, dpath) in subdirs {
        walk_dir(
            &dpath,
            depth + 1,
            max_depth,
            needle,
            home,
            max_results,
            seen,
            results,
        );
        if results.len() >= max_results {
            return;
        }
    }
}

pub fn run(args: &[String]) -> i32 {
    let mut query: Option<String> = None;
    let mut roots: Vec<PathBuf> = Vec::new();
    let mut max_depth: usize = 4;
    let mut limit: usize = 25;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--root" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    roots.push(PathBuf::from(v));
                }
            }
            "--max-depth" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    if let Ok(n) = v.parse::<isize>() {
                        max_depth = n.max(1) as usize;
                    }
                }
            }
            "--limit" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    if let Ok(n) = v.parse::<isize>() {
                        limit = n.clamp(1, 100) as usize;
                    }
                }
            }
            other if !other.starts_with('-') && query.is_none() => {
                query = Some(other.to_string());
            }
            _ => {}
        }
        i += 1;
    }

    let Some(query) = query else {
        eprintln!("Usage: arch-dotfiles-helper search-files <query> [--root DIR] [--max-depth N] [--limit N]");
        return 2;
    };

    let home = home_dir();
    if roots.is_empty() {
        roots = default_roots(&home);
    }

    let needle = query.trim().to_lowercase();
    let mut results = Vec::new();
    if !needle.is_empty() {
        let mut seen = HashSet::new();
        for root in &roots {
            if !root.is_dir() {
                continue;
            }
            walk_dir(
                root,
                0,
                max_depth,
                &needle,
                &home,
                limit,
                &mut seen,
                &mut results,
            );
            if results.len() >= limit {
                break;
            }
        }
    }

    let mut out = String::with_capacity(512);
    out.push_str("{\"query\":");
    out.push_str(&quote(&query));
    out.push_str(",\"roots\":[");
    for (idx, r) in roots.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        out.push_str(&quote(&r.to_string_lossy()));
    }
    out.push_str("],\"results\":[");
    for (idx, m) in results.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        out.push_str("{\"name\":");
        out.push_str(&quote(&m.name));
        out.push_str(",\"path\":");
        out.push_str(&quote(&m.path));
        out.push_str(",\"relPath\":");
        out.push_str(&quote(&m.rel_path));
        out.push_str(",\"kind\":");
        out.push_str(&quote(m.kind));
        out.push('}');
    }
    out.push_str("]}\n");

    let _ = io::stdout().write_all(out.as_bytes());
    0
}
