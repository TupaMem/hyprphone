pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../core"

/**
 * hyprphone: media, notifications and alarms each at a volume of their own.
 *
 * The levels are the volumes of three sinks in front of the phone's speaker, made by
 * hyprphone-levels.service (config/pipewire/hyprphone-levels.conf); WirePlumber remembers
 * them. "Media" is always the default sink, whichever that is, as for the volume keys.
 * Without that service `split` is false: there is one level, and all sounds share it.
 */
Singleton {
    id: root

    readonly property PwNode speaker: node("eidolon-phone")
    readonly property PwNode mediaSink: node("hyprphone.media")
    readonly property PwNode notificationSink: node("hyprphone.notification")
    readonly property PwNode alarmSink: node("hyprphone.alarm")
    readonly property bool split: [speaker, mediaSink, notificationSink, alarmSink].every(n => n !== null && n.ready)

    function node(name: string): PwNode { return Pipewire.nodes.values.find(n => n.name === name) ?? null; }
    PwObjectTracker { objects: [root.speaker, root.mediaSink, root.notificationSink, root.alarmSink].filter(n => n !== null) }

    // plumbing that no list of devices or programs should show
    function hidden(name: string): bool {
        return name === "eidolon-phone" && root.split || name.startsWith("hyprphone.") && name !== "hyprphone.media";
    }

    // ── The levels ──
    readonly property bool ringing: AlarmService.ringing || TimerService.overflowing
    // what the volume keys move
    readonly property string keys: root.split && root.ringing ? "alarm" : CallSound.active ? "call" : "media"
    readonly property var kinds: (CallSound.active ? ["call"] : []).concat(root.split ? ["media", "notification", "alarm"] : ["media"])
    // an alarm that cannot be heard is none; the scale is cubic, this is some -30 dB
    readonly property real leastAlarm: 0.3

    readonly property var levels: ({
        media: {
            name: I18nService.tr("Media"),
            value: Audio.muted ? 0 : Math.min(1, Audio.volume),
            icon: Audio.muted ? "volume_off" : Audio.volume > 0.5 ? "volume_up" : Audio.volume > 0 ? "volume_down" : "volume_mute",
            least: 0, enabled: true
        },
        notification: {
            name: I18nService.tr("Notifications"),
            value: Notifications.mode !== 0 ? 0 : root.notificationSink?.audio?.volume ?? 0,
            icon: Notifications.mode === 0 ? "notifications" : "notifications_off",
            // Do Not Disturb is not left by moving a slider
            least: 0, enabled: Notifications.mode !== 2
        },
        alarm: {
            name: I18nService.tr("Alarm"),
            value: root.alarmSink?.audio?.volume ?? 0,
            icon: "alarm",
            least: root.leastAlarm, enabled: true
        },
        call: {
            name: I18nService.tr("Call"),
            value: CallSound.level / CallSound.steps,
            icon: "call",
            // Android's lowest step can still be heard
            least: 1 / CallSound.steps, enabled: true
        }
    })

    function set(kind: string, v: real): void {
        if (kind === "media") {
            if (Audio.muted && v > 0) Audio.setMuted(false);
            Audio.setVolume(v);
        } else if (kind === "notification") {
            if (Notifications.mode === 2) return;
            // all the way down is "silent"
            Notifications.mode = v > 0 ? 0 : 1;
            if (v > 0) Audio.setNodeVolume(root.notificationSink, v);
        } else if (kind === "alarm") {
            Audio.setNodeVolume(root.alarmSink, Math.max(root.leastAlarm, v));
        } else if (kind === "call") {
            CallSound.setVolume(v);
        }
    }

    // The bell: sound and silent. From Do Not Disturb it goes back to sound.
    function toggleSilent(): void { Notifications.mode = Notifications.mode === 0 ? 1 : 0; }

    // Silent is silent for programs too: their notification sounds come to this sink
    function _hush(): void {
        const sink = root.notificationSink;
        if (!sink?.ready) return;
        sink.audio.muted = Notifications.mode !== 0;
        // it was taken down to nothing before
        if (Notifications.mode === 0 && sink.audio.volume < 0.1) sink.audio.volume = 0.5;
    }
    Connections {
        target: Notifications
        function onModeChanged() { root._hush(); }
    }

    // Whatever turns the alarm down or off, it stays to be heard
    function _keepAlarm(): void {
        const audio = root.alarmSink?.ready ? root.alarmSink.audio : null;
        if (!audio) return;
        if (audio.muted) audio.muted = false;
        if (audio.volume < root.leastAlarm - 0.001) audio.volume = root.leastAlarm;
    }
    Connections {
        target: root.alarmSink?.ready ? root.alarmSink.audio : null
        function onVolumeChanged() { root._keepAlarm(); }
        function onMutedChanged() { root._keepAlarm(); }
    }

    // ── The speaker behind them ──
    // It stays at 100 %, or it would turn the alarm down too. Anything else there is the
    // one level from before the split: it becomes the media level.
    property real _media: -1
    function _settle(): void {
        if (!root.split) return;
        const from = root.speaker.audio, media = root.mediaSink.audio;
        const first = root._media < 0;
        if (from.muted || Math.abs(from.volume - 1) > 0.001) {
            media.volume = Math.min(1, from.volume);
            media.muted = from.muted;
            // the very first time: not suddenly louder than everything was
            const bell = root.notificationSink.audio, alarm = root.alarmSink.audio;
            if (first && bell.volume > 0.999 && alarm.volume > 0.999) {
                bell.volume = Math.max(0.1, media.volume);
                alarm.volume = 0.8;
            }
            from.volume = 1;
            from.muted = false;
        }
        root._media = media.volume;
        // chosen by hand once, it would stay the default sink
        if (Audio.sink === root.speaker) Audio.setDefaultSink(root.mediaSink);
        root._hush();
        root._keepAlarm();
    }
    Connections {
        target: root.split ? root.speaker.audio : null
        function onVolumeChanged() { settle.restart(); }
        function onMutedChanged() { settle.restart(); }
    }
    Connections {
        target: root.split ? root.mediaSink.audio : null
        function onVolumeChanged() { root._media = root.mediaSink.audio.volume; }
    }
    // WirePlumber gives new sinks their remembered volumes and chooses the default first
    Timer { id: settle; interval: 400; onTriggered: root._settle() }
    onSplitChanged: {
        if (split) return settle.restart();
        settle.stop();
        // the three sinks went away and music goes on at the speaker's 100 %
        if (root._media >= 0 && root.speaker?.ready) root.speaker.audio.volume = root._media;
    }

    // ── Notifications follow the media to headphones; the alarm stays on the speaker ──
    readonly property int _notificationOut: node("hyprphone.notification.out")?.id ?? -1
    readonly property string _other: Audio.sink && Audio.sink !== mediaSink && Audio.sink !== speaker ? Audio.sink.name : ""
    readonly property string _way: `${_notificationOut} ${_other}`
    on_WayChanged: follow.restart()
    Timer {
        id: follow
        interval: 200
        running: true
        onTriggered: {
            if (root._notificationOut < 0) return;
            if (mover.running) return follow.restart();
            const id = String(root._notificationOut);
            mover.command = root._other !== "" ? ["pw-metadata", id, "target.object", root._other] : ["pw-metadata", "-d", id, "target.object"];
            mover.running = true;
        }
    }
    Process { id: mover }

    // ── The volume keys move the alarm while it rings (scripts/volume-key.sh, which finds a call by itself) ──
    readonly property string _keySink: root.keys === "alarm" ? String(root.alarmSink.id) : ""
    on_KeySinkChanged: _tellKeys()
    Component.onCompleted: _tellKeys() // an earlier shell may have left one
    function _tellKeys(): void {
        if (teller.running) return; // it looks again when it is done
        teller.told = root._keySink;
        teller.command = ["sh", "-c", 'printf %s "$1" > "${XDG_RUNTIME_DIR:-/tmp}/hyprphone-volume-keys"', "sh", root._keySink];
        teller.running = true;
    }
    Process {
        id: teller
        property string told
        onExited: if (told !== root._keySink) root._tellKeys()
    }

    // ── Playing at a level ──
    /** The command that plays, sent to the sink of that kind. */
    function routed(kind: string, command: var): var {
        if (!root.split || kind === "media") return command;
        const sink = `hyprphone.${kind}`;
        // for either way a player takes, and at full volume whatever it was given in a mixer
        return ["env", `PIPEWIRE_NODE=${sink}`, "PIPEWIRE_PROPS={ state.restore-props = false }",
            `PULSE_SINK=${sink}`, "PULSE_PROP=state.restore-props=false"].concat(command);
    }

    /** Lets a level just chosen be heard. */
    function sample(kind: string): void {
        if (root.ringing || kind === "media" || kind === "call" || !root.split) return;
        if (kind === "notification" && Notifications.mode !== 0) return;
        const command = kind === "alarm" ? AlarmService.ringtoneCommand : Audio.notificationCommand;
        sampler.running = false;
        sampler.command = ["timeout", "2"].concat(root.routed(kind, command));
        sampler.running = true;
    }
    Process { id: sampler }
}
