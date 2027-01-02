//! What runs in a terminal's window, for Back (data/back.json, `programs`): the kernel knows
//! which process group each pty has in front, and /proc tells it without asking the terminal.
//!
//! One window can have several ptys behind it (tabs, footclient's server), and nothing says
//! which one is on the screen: the caller gets them all. What runs at the other end of ssh or
//! inside tmux is not seen, only ssh and tmux.
use std::collections::BTreeSet;
use std::fs;

/// These run their command on a pty of its own; what counts is that command.
const WRAPPERS: [&str; 3] = ["sudo", "doas", "script"];

#[derive(Debug, Clone, Default)]
struct Process {
    pid: i32,
    parent: i32,
    group: i32,
    /// The pty it runs on, 0 for none, and the group in front there.
    tty: i32,
    front: i32,
    name: String,
}

/// The programs in front, one list for each pty of this window's process. A pipeline is
/// several programs (`git log` and its `less`).
pub fn programs(window: i32) -> Vec<Vec<String>> {
    in_front(&processes(), window)
}

fn processes() -> Vec<Process> {
    let Ok(dir) = fs::read_dir("/proc") else { return Vec::new() };
    dir.flatten()
        .filter(|e| e.file_name().as_encoded_bytes().first().is_some_and(u8::is_ascii_digit))
        .filter_map(|e| parse(&fs::read_to_string(e.path().join("stat")).ok()?))
        .collect()
}

/// /proc/PID/stat: `PID (NAME) STATE PARENT GROUP SESSION TTY FRONT ...`; NAME may hold anything.
fn parse(stat: &str) -> Option<Process> {
    let (pid, rest) = stat.split_once(" (")?;
    let (name, rest) = rest.rsplit_once(") ")?;
    let numbers: Vec<i32> = rest.split(' ').skip(1).take(5).filter_map(|n| n.parse().ok()).collect();
    let [parent, group, _, tty, front] = numbers[..] else { return None };
    Some(Process { pid: pid.parse().ok()?, parent, group, tty, front, name: name.to_string() })
}

fn in_front(all: &[Process], window: i32) -> Vec<Vec<String>> {
    // a terminal started from another one sits on that one's pty itself
    let own = all.iter().find(|p| p.pid == window).map_or(0, |p| p.tty);
    below(all, window, own).into_iter().map(|(tty, front)| on(all, tty, front)).collect()
}

/// The ptys other than `own` that processes under this one run on, the nearest only: a
/// terminal inside the terminal has its own window.
fn below(all: &[Process], parent: i32, own: i32) -> BTreeSet<(i32, i32)> {
    let mut found = BTreeSet::new();
    for p in all.iter().filter(|p| p.parent == parent && p.pid != parent) {
        if p.tty != 0 && p.tty != own {
            found.insert((p.tty, p.front));
        } else {
            found.extend(below(all, p.pid, own));
        }
    }
    found
}

fn on(all: &[Process], tty: i32, front: i32) -> Vec<String> {
    let group: Vec<&Process> = all.iter().filter(|p| p.tty == tty && p.group == front).collect();
    let inner = group.iter().filter(|p| WRAPPERS.contains(&p.name.as_str())).find_map(|p| below(all, p.pid, tty).pop_first());
    match inner {
        Some((tty, front)) => on(all, tty, front),
        None => group.iter().map(|p| p.name.clone()).collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(pid: i32, parent: i32, group: i32, tty: i32, front: i32, name: &str) -> Process {
        Process { pid, parent, group, tty, front, name: name.into() }
    }

    #[test]
    fn a_line_of_proc() {
        let p = parse("812 (tmux: client) x) S 700 812 700 34817 812 4194304 1 0").unwrap();
        assert_eq!((p.pid, p.parent, p.group, p.tty, p.front), (812, 700, 812, 34817, 812));
        assert_eq!(p.name, "tmux: client) x");
        assert!(parse("").is_none());
    }

    #[test]
    fn the_prompt_a_program_and_a_pipeline() {
        let mut all = vec![p(10, 1, 10, 0, -1, "foot"), p(11, 10, 11, 5, 11, "bash")];
        assert_eq!(in_front(&all, 10), [["bash"]]);
        all[1].front = 12;
        all.push(p(12, 11, 12, 5, 12, "git"));
        all.push(p(13, 12, 12, 5, 12, "less"));
        all.push(p(14, 11, 14, 5, 12, "make")); // in the background
        assert_eq!(in_front(&all, 10), [["git", "less"]]);
        assert!(in_front(&all, 99).is_empty());
    }

    #[test]
    fn sudo_is_looked_through() {
        let all = [
            p(10, 1, 10, 0, -1, "foot"),
            p(11, 10, 11, 5, 12, "bash"),
            p(12, 11, 12, 5, 12, "sudo"),
            p(13, 12, 13, 6, 14, "sudo"),
            p(14, 13, 14, 6, 14, "vim"),
        ];
        assert_eq!(in_front(&all, 10), [["vim"]]);
        // without a pty of its own (an older sudo) they are one group
        let all = [all[0].clone(), all[1].clone(), all[2].clone(), p(14, 12, 12, 5, 12, "vim")];
        assert_eq!(in_front(&all, 10), [["sudo", "vim"]]);
    }

    #[test]
    fn several_ptys_and_a_terminal_in_a_terminal() {
        let all = [
            p(10, 1, 10, 0, -1, "foot"), // --server, two windows
            p(11, 10, 11, 5, 11, "bash"),
            p(12, 10, 12, 6, 13, "zsh"),
            p(13, 12, 13, 6, 13, "foot"), // started from the second
            p(14, 13, 14, 7, 15, "sh"),
            p(15, 14, 15, 7, 15, "vim"),
        ];
        assert_eq!(in_front(&all, 10), [["bash"], ["foot"]]);
        assert_eq!(in_front(&all, 13), [["vim"]]);
    }
}
