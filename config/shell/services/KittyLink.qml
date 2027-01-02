pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: the line to the kitty in front, for TerminalMenu. kitty listens on a socket of
// its own process (scripts/terminal/hyprphone.conf) and answers what kitty_touch.py knows,
// which lists the requests; nothing else gets through. The line is kept until another kitty
// is in front.
Singleton {
    id: root

    readonly property bool connected: sock.connected
    readonly property string kitten: Quickshell.shellPath("scripts/terminal/kitty_touch.py")
    property var waiting: [] // who gets the answers, in the order of the requests
    property var early: []   // asked before the line was there
    property var next: null  // the newest of `follow` while one is under way
    property bool following: false

    function attach(pid: string): void {
        const path = `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/hyprphone-kitty-${pid}`;
        if (sock.connected && sock.path === path) return;
        sock.connected = false;
        root.forget();
        sock.path = path;
        sock.connected = true;
    }
    function forget(): void {
        root.waiting = [];
        root.early = [];
        root.next = null;
        root.following = false;
    }

    // `then` gets the answer, if there is one
    function ask(args: var, then: var): void {
        if (!sock.connected) {
            root.early.push([args, then]);
            return;
        }
        root.waiting.push(then ?? (() => {}));
        sock.write("\x1bP@kitty-cmd" + JSON.stringify({ cmd: "kitten", version: [0, 26, 0], no_response: false,
            payload: { kitten: root.kitten, args: args.map(String) } }) + "\x1b\\");
        sock.flush();
    }
    // A finger on its way: what lies between the last answer and now is left out
    function follow(args: var, then: var): void {
        if (root.following) {
            root.next = [args, then];
            return;
        }
        root.following = true;
        root.ask(args, answer => {
            root.following = false;
            then(answer);
            const next = root.next;
            root.next = null;
            if (next) root.follow(next[0], next[1]);
        });
    }

    Socket {
        id: sock
        parser: SplitParser {
            splitMarker: "\x1b\\"
            onRead: reply => {
                const then = root.waiting.shift();
                let answer = {};
                try {
                    const all = JSON.parse(reply.slice(reply.indexOf("{")));
                    answer = JSON.parse(all.data ?? "{}");
                    if (!all.ok) console.warn("hyprphone: kitty:", all.error);
                } catch (e) {
                    console.warn("hyprphone: kitty answered", reply);
                }
                if (then) then(answer);
            }
        }
        onConnectedChanged: {
            const early = root.early;
            root.forget();
            if (connected) early.forEach(e => root.ask(e[0], e[1]));
        }
    }
}
