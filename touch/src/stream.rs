//! $XDG_RUNTIME_DIR/hyprphone-touch.sock: gestures to the shell, line by line, and a few
//! words back. The lines are listed in engine.rs. Writes never block: a client that cannot
//! keep up or went away is dropped.
use std::collections::BTreeSet;
use std::env;
use std::io::{self, Read, Write};
use std::os::fd::{AsRawFd, RawFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;

pub fn path() -> PathBuf {
    PathBuf::from(env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into())).join("hyprphone-touch.sock")
}

struct Client {
    sock: UnixStream,
    unread: String,
    /// It asked to hold touch (hyprphone-screen, the screen is dark): no shell.
    holds: bool,
    /// It only wants to know that a finger landed (hyprphone-screen, a screen lit by a
    /// cable): no shell either.
    watches: bool,
    /// What it said is so now (`WORD 1`, until `WORD 0`): engine.rs lists the words.
    says: BTreeSet<String>,
}

pub struct Stream {
    listener: Option<UnixListener>,
    clients: Vec<Client>,
    greeting: &'static str,
    /// How the picture lies on the panel, as the shell said last.
    pub turn: u8,
}

impl Stream {
    pub fn open() -> Self {
        let path = path();
        let _ = std::fs::remove_file(&path);
        let listener = match UnixListener::bind(&path).and_then(|l| l.set_nonblocking(true).map(|_| l)) {
            Ok(l) => Some(l),
            Err(e) => {
                eprintln!("touch-shell: no stream for the shell at {}: {e}", path.display());
                None
            }
        };
        Stream { listener, clients: Vec::new(), greeting: "hello watch", turn: 0 }
    }

    /// Whether touch-shell holds the touchscreen (`hello owner`) or only reads along.
    pub fn set_owner(&mut self, owner: bool) {
        let greeting = if owner { "hello owner" } else { "hello watch" };
        if greeting != self.greeting {
            self.greeting = greeting;
            self.send(greeting);
        }
    }

    pub fn fds(&self) -> impl Iterator<Item = RawFd> + '_ {
        self.listener.iter().map(|l| l.as_raw_fd()).chain(self.clients.iter().map(|c| c.sock.as_raw_fd()))
    }

    /// Takes new clients and reads what the others said; notices who went away.
    pub fn serve(&mut self) {
        while let Some(Ok((sock, _))) = self.listener.as_ref().map(|l| l.accept()) {
            let mut c = Client { sock, unread: String::new(), holds: false, watches: false, says: BTreeSet::new() };
            if c.sock.set_nonblocking(true).is_ok() && c.say(self.greeting) {
                self.clients.push(c);
            }
        }
        let owner = self.greeting == "hello owner";
        let turn = &mut self.turn;
        self.clients.retain_mut(|c| c.hear(owner, turn));
    }

    /// A shell is connected and follows gestures.
    pub fn listening(&self) -> bool {
        self.clients.iter().any(|c| !c.holds && !c.watches)
    }

    pub fn held(&self) -> bool {
        self.clients.iter().any(|c| c.holds)
    }

    pub fn shell_says(&self, word: &str) -> bool {
        self.clients.iter().any(|c| c.says.contains(word))
    }

    pub fn send(&mut self, line: &str) {
        self.clients.retain_mut(|c| c.holds || c.watches || c.say(line));
    }

    /// A finger landed.
    pub fn touched(&mut self) {
        self.clients.retain_mut(|c| !c.watches || c.say("touched"));
    }
}

impl Client {
    fn say(&mut self, line: &str) -> bool {
        self.sock.write_all(format!("{line}\n").as_bytes()).is_ok()
    }

    /// False: it went away.
    fn hear(&mut self, owner: bool, turn: &mut u8) -> bool {
        let mut buf = [0u8; 256];
        let alive = loop {
            match self.sock.read(&mut buf) {
                Ok(0) => break false,
                Ok(n) => self.unread.push_str(&String::from_utf8_lossy(&buf[..n])),
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => break true,
                Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
                Err(_) => break false,
            }
        };
        while let Some(i) = self.unread.find('\n') {
            let line: String = self.unread.drain(..=i).collect();
            match line.trim().split_once(' ') {
                None if line.trim() == "hold" => {
                    self.holds = true;
                    self.say(if owner { "held" } else { "watching" });
                }
                None if line.trim() == "touches" => self.watches = true,
                Some(("turn", n)) => *turn = n.parse().unwrap_or(0),
                Some((word, "1")) if self.says.len() < 16 => {
                    self.says.insert(word.to_string());
                }
                Some((word, "0")) => {
                    self.says.remove(word);
                }
                _ => {}
            }
        }
        alive && self.unread.len() < 4096
    }
}
