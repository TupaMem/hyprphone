//! The Hyprland IPC socket.
use std::env;
use std::io::{self, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

/// A compositor that does not answer must not hang the caller (the power key above all).
const REPLY_TIMEOUT: Duration = Duration::from_secs(1);

/// `.socket.sock` takes requests, `.socket2.sock` sends events.
pub fn socket_path(name: &str) -> io::Result<PathBuf> {
    let runtime = env::var("XDG_RUNTIME_DIR").map_err(|_| io::Error::other("XDG_RUNTIME_DIR is not set"))?;
    let sig = env::var("HYPRLAND_INSTANCE_SIGNATURE")
        .map_err(|_| io::Error::other("HYPRLAND_INSTANCE_SIGNATURE is not set: run inside a Hyprland session"))?;
    Ok(PathBuf::from(runtime).join("hypr").join(sig).join(name))
}

/// One request to the Hyprland IPC socket; the reply is read until the server closes it.
fn request(req: &str) -> io::Result<String> {
    let mut sock = UnixStream::connect(socket_path(".socket.sock")?)?;
    sock.set_read_timeout(Some(REPLY_TIMEOUT))?;
    sock.write_all(req.as_bytes())?;
    let mut reply = String::new();
    sock.read_to_string(&mut reply)?;
    Ok(reply)
}

pub fn json(req: &str) -> Option<serde_json::Value> {
    serde_json::from_str(&request(req).ok()?).ok()
}

/// How the picture lies on the phone's own panel, the first monitor (0: upright, or unknown).
pub fn transform() -> u8 {
    json("j/monitors").and_then(|m| m[0]["transform"].as_u64()).and_then(|t| u8::try_from(t).ok()).unwrap_or(0)
}

/// Hyprland 0.55+ with a Lua config takes dispatchers and options in Lua syntax only.
pub fn uses_lua() -> bool {
    json("j/status").is_some_and(|v| v["configProvider"] == "lua")
}

/// A dispatcher in the old words (`workspace 3`), sent in the syntax Hyprland takes.
pub fn dispatch(cmd: &str, lua: bool) -> io::Result<()> {
    let reply = request(&format!("dispatch {}", if lua { crate::actions::to_lua(cmd) } else { cmd.to_string() }))?;
    if reply.trim() == "ok" { Ok(()) } else { Err(io::Error::other(reply.trim().to_string())) }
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
