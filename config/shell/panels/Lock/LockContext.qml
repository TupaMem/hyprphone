pragma Singleton
pragma ComponentBehavior: Bound
import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

/**
 * What the lock knows: the characters typed so far and what PAM says to them.
 */
Scope {
    id: root

    signal unlocked()
    signal refused()

    // what was tapped on the lock: the notification to open once it is unlocked, -1 all of them
    property int openAfter: 0

    // the keys are up: somebody is about to unlock
    property bool entering: false

    property string currentText: ""
    property bool checking: false
    // what PAM said when it refused, e.g. that the account is locked for some minutes
    property string error: ""
    property bool fingerprint: false
    // from `passwd -S`: P a password, NP none, L one that nothing matches; "" unknown
    property string passwordState: ""
    readonly property bool openWithoutPassword: passwordState === "NP"
    readonly property bool cannotUnlock: passwordState === "L" && !fingerprint

    function type(text: string): void {
        if (root.checking) return;
        root.error = "";
        root.currentText += text;
    }
    function backspace(): void { if (!root.checking) root.currentText = root.currentText.slice(0, -1); }
    function clear(): void { if (!root.checking) root.currentText = ""; }

    function submit(): void {
        if (root.checking) return;
        root.checking = true;
        root.error = "";
        pam.said = "";
        if (!pam.start()) root.refuse(I18nService.tr("Could not check the password"));
    }

    function refuse(why: string): void {
        root.checking = false;
        root.currentText = "";
        root.error = why;
        root.refused();
    }

    // the password may have been set since the last look
    function lookAgain(): void { accountCheck.running = true; }

    function begin(): void {
        root.openAfter = 0;
        root.entering = false;
        root.checking = false;
        root.currentText = "";
        root.error = "";
        root.lookAgain();
        if (root.fingerprint) fingerPam.start();
    }

    function end(): void {
        root.entering = false;
        root.checking = false;
        root.currentText = "";
        root.error = "";
        if (fingerPam.active) fingerPam.abort();
    }

    // half a password does not stay on the screen
    Timer {
        interval: 30000
        running: root.currentText !== "" && !root.checking
        onTriggered: root.clear()
    }

    PamContext {
        id: pam
        property string said: ""
        onPamMessage: {
            if (responseRequired) respond(root.currentText);
            else if (message !== "") said = message;
        }
        onCompleted: result => {
            if (result === PamResult.Success) root.unlocked();
            else root.refuse(said !== "" ? said : result === PamResult.Error ? I18nService.tr("Could not check the password") : I18nService.tr("Wrong, try again"));
        }
    }

    PamContext {
        id: fingerPam
        configDirectory: "pam"
        config: "fprintd.conf"
        onCompleted: result => {
            if (result === PamResult.Success) root.unlocked();
            else if (result === PamResult.Error && GlobalStates.screenLocked) fingerAgain.restart();
        }
    }
    Timer { id: fingerAgain; interval: 1000; onTriggered: if (GlobalStates.screenLocked) fingerPam.start() }

    Process {
        id: accountCheck
        running: true
        command: ["sh", "-c", "passwd -S 2>/dev/null | cut -d' ' -f2; fprintd-list \"$(id -un)\" 2>/dev/null | grep -c 'Fingerprints for user'"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.fingerprint = lines.length > 0 && Number(lines[lines.length - 1]) > 0;
                root.passwordState = lines.length > 1 ? lines[0].trim() : "";
            }
        }
    }
}
