import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../widgets"
import "../../core"
import "../../services"

Rectangle {
    id: root
    height: (PhoneConfig.enabled ? 52 : 40) * Appearance.effectiveScale
    implicitHeight: height
    Layout.preferredHeight: height
    radius: height / 2
    
    color: Appearance.m3colors.m3surfaceContainerHigh
    
    // Removed the separator line as it was causing visual issues.
    
    property var launcherContent
    readonly property bool focused: input.activeFocus

    // hyprphone: the whole pill is the tap target; a tap focuses the field and opens the
    // on-screen keyboard even when the field already has focus (the input method only
    // raises the keyboard when focus arrives, so a second tap after hiding it did nothing)
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: {
            input.forceActiveFocus();
            if (PhoneConfig.enabled)
                OnScreenKeyboard.show();
        }
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 20 * Appearance.effectiveScale
        anchors.rightMargin: 20 * Appearance.effectiveScale
        spacing: 8 * Appearance.effectiveScale
        
        TextInput {
            id: input
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - searchIcon.width - parent.spacing
            font.pixelSize: Appearance.font.pixelSize.normal
            font.family: Appearance.font.family.main
            color: Appearance.m3colors.m3onSurface
            // hyprphone: on the phone the drawer opens on the apps, not on the keyboard
            focus: !PhoneConfig.enabled

            // hyprphone: a tap on the text line itself; the field takes that press, so the
            // pill's tap area behind it never saw it, and squeekboard and Stevia (unlike
            // hyprphone-kbd) did not always come up from the field's focus alone
            TapHandler {
                enabled: PhoneConfig.enabled
                onTapped: OnScreenKeyboard.show()
            }

            Timer {
                id: focusTimer
                interval: 100
                repeat: false
                onTriggered: input.forceActiveFocus()
            }

            Component.onCompleted: {
                if (GlobalStates.launcherOpen && !PhoneConfig.enabled) {
                    focusTimer.start();
                }
            }

            Connections {
                target: GlobalStates
                function onLauncherOpenChanged() {
                    if (GlobalStates.launcherOpen) {
                        if (input) input.text = "";
                        if (!PhoneConfig.enabled) focusTimer.start();
                    } else {
                        if (input) input.text = "";
                        if (input && PhoneConfig.enabled) input.focus = false;
                        if (PhoneConfig.enabled && OnScreenKeyboard.visible) OnScreenKeyboard.hide();
                    }
                }
            }

            Connections {
                target: LauncherSearch
                function onQueryChanged() { Qt.callLater(input.follow); }
            }
            // hyprphone: the sign of a mode is the chip under the field, not a letter in it.
            // Later, when the query, its mode and its words agree again.
            function follow(): void {
                if (input.text === LauncherSearch.typed) return;
                input.text = LauncherSearch.typed;
                debounceTimer.stop(); // nothing was typed
                if (input.cursorPosition < input.length) input.cursorPosition = input.length;
                if (GlobalStates.launcherOpen) input.forceActiveFocus();
            }

            Text {
                text: LauncherSearch.mode ? LauncherSearch.mode.hint
                    : AppLaunch.picker ? I18nService.tr("Search apps")
                    : PhoneConfig.enabled ? I18nService.tr("Search apps, settings and actions")
                    : I18nService.tr("Search apps, files or commands...")
                visible: !input.text
                color: Appearance.m3colors.m3onSurfaceVariant
                opacity: 0.6
                font: input.font
            }
            
            onTextChanged: {
                debounceTimer.restart()
            }

            Timer {
                id: debounceTimer
                interval: 20
                onTriggered: LauncherSearch.type(input.text)
            }

            Keys.onPressed: (event) => {
                if (!root.launcherContent) return;

                if (event.key === Qt.Key_Backspace && input.text === "" && LauncherSearch.mode) {
                    LauncherSearch.chooseMode("");
                    event.accepted = true;
                    return;
                }

                // Cheatsheet toggle — only when input empty so "/" can be used for division (math)
                if (event.key === Qt.Key_Slash) {
                    if (input.text.trim().length !== 0) return;
                    if (root.launcherContent.cheatsheetOpen !== undefined) {
                        root.launcherContent.cheatsheetOpen = !root.launcherContent.cheatsheetOpen;
                        event.accepted = true;
                        return;
                    }
                }
                if (root.launcherContent.cheatsheetOpen && event.key === Qt.Key_Escape) {
                    root.launcherContent.cheatsheetOpen = false;
                    event.accepted = true;
                    return;
                }
                
                const isEmojiGrid = LauncherSearch.isEmojiMode;
                const isWallGrid = LauncherSearch.isWallMode;
                const emojiFlat = isEmojiGrid && root.launcherContent && root.launcherContent.emojiView ? root.launcherContent.emojiView.flat : null;
                const navResults = isEmojiGrid ? emojiFlat : LauncherSearch.results;
                const total = navResults ? navResults.length : 0;
                if (total <= 0) return;

                const isGrid = (!LauncherSearch.isPluginSearch && !LauncherSearch.query) || isEmojiGrid || isWallGrid;
                let cols = 1;
                if (isGrid) {
                    if (isEmojiGrid) cols = root.launcherContent.emojiColumns;
                    else if (isWallGrid) cols = root.launcherContent.wallColumns || 2;
                    else cols = root.launcherContent.gridColumns || 5;
                }
                const lc = root.launcherContent;

                if (event.key === Qt.Key_Up) {
                    lc.isKeyboardNavigation = true;
                    if (isEmojiGrid) lc.selectedIndex = lc.emojiNavigate(0, -1);
                    else if (isWallGrid) lc.selectedIndex = lc.wallNavigate(0, -1);
                    else lc.selectedIndex = Math.max(0, lc.selectedIndex - cols);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    lc.isKeyboardNavigation = true;
                    if (isEmojiGrid) lc.selectedIndex = lc.emojiNavigate(0, 1);
                    else if (isWallGrid) lc.selectedIndex = lc.wallNavigate(0, 1);
                    else lc.selectedIndex = Math.min(Math.max(0, total - 1), lc.selectedIndex + cols);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left) {
                    if (isGrid) {
                        lc.isKeyboardNavigation = true;
                        if (isEmojiGrid) lc.selectedIndex = lc.emojiNavigate(-1, 0);
                        else if (isWallGrid) lc.selectedIndex = lc.wallNavigate(-1, 0);
                        else lc.selectedIndex = Math.max(0, lc.selectedIndex - 1);
                        event.accepted = true;
                    }
                } else if (event.key === Qt.Key_Right) {
                    if (isGrid) {
                        lc.isKeyboardNavigation = true;
                        if (isEmojiGrid) lc.selectedIndex = lc.emojiNavigate(1, 0);
                        else if (isWallGrid) lc.selectedIndex = lc.wallNavigate(1, 0);
                        else lc.selectedIndex = Math.min(total - 1, lc.selectedIndex + 1);
                        event.accepted = true;
                    }
                } else if (event.key === Qt.Key_Delete) {
                    if (LauncherSearch.isClipboardMode && lc.selectedIndex >= 0 && lc.selectedIndex < total) {
                        LauncherSearch.deleteClipboardItem(LauncherSearch.results[lc.selectedIndex]);
                        event.accepted = true;
                    }
                }
            }

            onAccepted: {
                if (root.launcherContent) root.launcherContent.executeSelected();
            }
        }

        MaterialSymbol {
            id: searchIcon
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            iconSize: (PhoneConfig.enabled ? 24 : 20) * Appearance.effectiveScale
            color: Appearance.m3colors.m3onSurfaceVariant
        }
    }
}
