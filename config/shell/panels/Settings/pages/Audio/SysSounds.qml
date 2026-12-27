import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

/** What sounds for a notification, an alarm and a timer. */
SettingSection {
    id: root
    symbol: "music_note"
    title: I18nService.tr("Sounds")
    also: ["Ringtone", "Audio Theme"]

    property string previewing: "" // "notification" | "alarm" | "ringtone" | ""
    function previewCommand(kind) {
        const custom = Config.options.sounds[kind];
        if (custom !== "") return ["ffplay", "-nodisp", "-autoexit", "-loglevel", "quiet", custom];
        const name = kind === "notification" ? "message-new-instant"
            : kind === "alarm" ? "alarm-clock-elapsed"
            : "complete";
        const local = `${Directories.home.replace("file://", "")}/.local/share/sounds/${Audio.audioTheme}/stereo/${name}`;
        const system = `/usr/share/sounds/${Audio.audioTheme}/stereo/${name}`;
        const freedesktop = `/usr/share/sounds/freedesktop/stereo/${name}`;
        return ["bash", "-c", `f='${local}.oga'; [ -f "$f" ] || f='${local}.ogg'; [ -f "$f" ] || f='${system}.oga'; [ -f "$f" ] || f='${system}.ogg'; [ -f "$f" ] || f='${freedesktop}.oga'; [ -f "$f" ] || f='${freedesktop}.ogg'; exec ffplay -nodisp -autoexit -loglevel quiet "$f"`];
    }

    function togglePreview(kind) {
        if (root.previewing === kind) {
            previewProc.running = false;
            root.previewing = "";
            return;
        }
        previewProc.running = false;
        previewProc.command = SoundLevels.routed(kind === "notification" ? kind : "alarm", root.previewCommand(kind));
        previewProc.running = true;
        root.previewing = kind;
    }

    PickRow {
        symbol: "library_music"
        title: I18nService.tr("Sound Theme")
        options: themeListProc.output.map(t => ({ value: t, text: t }))
        value: Config.options.sounds.theme
        onPicked: value => Config.options.sounds.theme = value
    }
    Tone { symbol: "notifications"; title: I18nService.tr("Notification Sound"); kind: "notification" }
    Tone { symbol: "alarm"; title: I18nService.tr("Alarm Sound"); kind: "alarm" }
    Tone { symbol: "timer"; title: I18nService.tr("Timer Sound"); kind: "ringtone" }

    // a tap chooses a file, the buttons play the sound and go back to the theme's
    component Tone: SettingRow {
        id: tone
        property string kind
        readonly property string file: Config.options.sounds[kind]
        readonly property bool plays: root.previewing === kind
        note: file !== "" ? file.split("/").pop() : I18nService.tr("Theme default")
        onTapped: soundPickerProc.open(kind)
        RowLayout {
            spacing: 0
            PhoneRoundButton { symbol: "close"; visible: tone.file !== ""; filled: false; onClicked: Config.options.sounds[tone.kind] = "" }
            PhoneRoundButton { symbol: tone.plays ? "stop" : "play_arrow"; toggled: tone.plays; onClicked: root.togglePreview(tone.kind) }
        }
    }

    Process {
        id: previewProc
        command: []
        onExited: previewClearTimer.restart()
    }
    Timer {
        id: previewClearTimer
        interval: 150
        onTriggered: if (!previewProc.running) root.previewing = ""
    }
    Process {
        id: soundPickerProc
        property string target: "notification"
        function open(which) {
            soundPickerProc.target = which;
            soundPickerProc.running = true;
        }
        command: [
            "zenity", "--file-selection", "--title=" + I18nService.tr("Select Sound"),
            "--file-filter=" + I18nService.tr("Audio") + " | *.oga *.ogg *.wav *.mp3 *.flac *.m4a",
            "--file-filter=" + I18nService.tr("All files") + " | *"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = this.text.trim();
                if (path === "") return;
                Config.options.sounds[soundPickerProc.target] = path;
            }
        }
    }
    Process {
        id: themeListProc
        property var output: ["freedesktop"]
        // NOTE: plain string (not template literal) — ${d} must reach bash verbatim.
        // XDG data dir (~/.local/share/sounds, where KDE installs) is scanned first
        command: ["bash", "-c", "for d in \"$HOME\"/.local/share/sounds/*/ /usr/share/sounds/*/; do [ -d \"${d}stereo\" ] && basename \"$d\"; done | awk '!seen[$0]++'"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").map(l => l.trim()).filter(l => l !== "");
                if (lines.length > 0) themeListProc.output = lines;
            }
        }
    }
}
