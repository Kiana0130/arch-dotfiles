mod json;
mod list_wallpapers;
mod proc_kill;
mod proc_snapshot;
mod screen_time;
mod search_files;

use std::env;
use std::process::ExitCode;

fn print_usage() {
    eprintln!(
        "Usage: arch-dotfiles-helper <subcommand> [args...]\n\
         \n\
         Subcommands:\n\
         \x20 search-files         On-demand local file search\n\
         \x20 proc-snapshot        Direct /proc delta snapshot reader\n\
         \x20 proc-kill            PID+starttime verified process signaler\n\
         \x20 list-wallpapers      Wallpaper directory scanner & state reader\n\
         \x20 screen-time-history  Daily/weekly Screen Time history reader"
    );
}

fn main() -> ExitCode {
    let mut args = env::args().skip(1);
    let Some(cmd) = args.next() else {
        print_usage();
        return ExitCode::from(2);
    };
    let rest: Vec<String> = args.collect();

    let code = match cmd.as_str() {
        "search-files" => search_files::run(&rest),
        "proc-snapshot" => proc_snapshot::run(&rest),
        "proc-kill" => proc_kill::run(&rest),
        "list-wallpapers" => list_wallpapers::run(&rest),
        "screen-time-history" => screen_time::run(&rest),
        "-h" | "--help" | "help" => {
            print_usage();
            0
        }
        other => {
            eprintln!("Unknown subcommand: {other}");
            print_usage();
            2
        }
    };

    ExitCode::from(code as u8)
}
