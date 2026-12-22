//! The Hyprland IPC socket, for programs that need it now and then (touch-shell has its own).
use std::env;
use std::io::{self, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

/// A compositor that does not answer must not hang the caller (the power key above all).
const REPLY_TIMEOUT: Duration = Duration::from_secs(1);

fn socket_path() -> io::Result<PathBuf> {
    let runtime = env::var("XDG_RUNTIME_DIR").map_err(|_| io::Error::other("XDG_RUNTIME_DIR is not set"))?;
    let sig = env::var("HYPRLAND_INSTANCE_SIGNATURE")
        .map_err(|_| io::Error::other("HYPRLAND_INSTANCE_SIGNATURE is not set: run inside a Hyprland session"))?;
    Ok(PathBuf::from(runtime).join("hypr").join(sig).join(".socket.sock"))
}

/// One request to the Hyprland IPC socket; the reply is read until the server closes it.
fn request(req: &str) -> io::Result<String> {
    let mut sock = UnixStream::connect(socket_path()?)?;
    sock.set_read_timeout(Some(REPLY_TIMEOUT))?;
    sock.write_all(req.as_bytes())?;
    let mut reply = String::new();
    sock.read_to_string(&mut reply)?;
    Ok(reply)
}

fn json(req: &str) -> Option<serde_json::Value> {
    serde_json::from_str(&request(req).ok()?).ok()
}

/// Hyprland 0.55+ with a Lua config takes dispatchers and options in Lua syntax only.
fn uses_lua() -> bool {
    json("j/status").is_some_and(|v| v["configProvider"] == "lua")
}

/// Draws the whole screen once, without changing anything: setting `cursor:zoom_factor`
/// (to the value it already has) makes Hyprland repaint every monitor. There is no
/// dispatcher for it.
pub fn redraw() -> io::Result<()> {
    let zoom = json("j/getoption cursor:zoom_factor").and_then(|v| v["float"].as_f64()).unwrap_or(1.0);
    let reply = request(&redraw_command(zoom, uses_lua()))?;
    if reply.trim() == "ok" { Ok(()) } else { Err(io::Error::other(reply.trim().to_string())) }
}

fn redraw_command(zoom: f64, lua: bool) -> String {
    if lua {
        format!("eval hl.config({{ cursor = {{ zoom_factor = {zoom} }} }})")
    } else {
        format!("keyword cursor:zoom_factor {zoom}")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn redraw_in_both_syntaxes() {
        assert_eq!(redraw_command(1.0, true), "eval hl.config({ cursor = { zoom_factor = 1 } })");
        assert_eq!(redraw_command(1.5, false), "keyword cursor:zoom_factor 1.5");
    }
}
