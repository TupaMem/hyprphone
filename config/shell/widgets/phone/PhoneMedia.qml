import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import "../../core"
import "../../services"
import ".."

/**
 * The media player as a tile. Across the whole width: cover, title, all buttons and the
 * position in the track. Half the width: cover, title and play. With nothing playing it
 * is one quiet line. A tap outside the buttons opens the app that plays.
 */
Item {
    id: root

    property bool wide: true
    signal openApp()

    readonly property bool active: MprisController.activePlayer !== null
    readonly property real s: Appearance.effectiveScale
    readonly property real coverSize: active && wide ? 56 * s : 44 * s

    component Control: PhoneRoundButton {
        filled: false
        implicitWidth: 44 * root.s
    }

    MouseArea { anchors.fill: parent; enabled: root.active; onClicked: root.openApp() }

    ColumnLayout {
        anchors { fill: parent; leftMargin: (root.active ? 12 : 10) * root.s; rightMargin: 10 * root.s; topMargin: 10 * root.s; bottomMargin: 10 * root.s }
        spacing: 8 * root.s

        RowLayout {
            Layout.fillWidth: true
            spacing: 12 * root.s

            Rectangle {
                id: cover
                Layout.preferredWidth: root.coverSize
                Layout.preferredHeight: root.coverSize
                radius: root.active ? 16 * root.s : height / 2
                color: root.active ? Appearance.colors.colSecondaryContainer : "transparent"
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "music_note"
                    iconSize: 26 * root.s
                    color: root.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: root.active ? MprisController.displayedArtFilePath : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(192, 192)
                    visible: false
                }
                Rectangle { id: artMask; anchors.fill: parent; radius: cover.radius; visible: false }
                OpacityMask { anchors.fill: parent; source: art; maskSource: artMask; visible: art.status === Image.Ready }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    text: root.active ? MprisController.trackTitle : I18nService.tr("Nothing is playing")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: root.active ? Font.DemiBold : Font.Normal
                    color: root.active ? Appearance.colors.colOnLayer3 : Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.active ? MprisController.trackArtist : ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
            }

            Control {
                visible: root.active && root.wide
                enabled: MprisController.canGoPrevious
                symbol: "skip_previous"
                onClicked: MprisController.previous()
            }
            PhoneRoundButton {
                visible: root.active
                implicitWidth: (root.wide ? 52 : 44) * root.s
                toggled: true
                enabled: MprisController.canTogglePlaying
                symbol: MprisController.isPlaying ? "pause" : "play_arrow"
                onClicked: MprisController.togglePlaying()
            }
            Control {
                visible: root.active && root.wide
                enabled: MprisController.canGoNext
                symbol: "skip_next"
                onClicked: MprisController.next()
            }
        }

        // Position in the track; dragged to another place it jumps there on release
        Item {
            id: seek
            visible: root.active && root.wide
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property bool known: MprisController.length > 0
            readonly property real shown: seekArea.pressed ? seekArea.at
                : known ? Math.max(0, Math.min(1, MprisController.position / MprisController.length)) : 0

            Rectangle {
                id: track
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 6 * root.s }
                height: 6 * root.s
                radius: height / 2
                color: Appearance.colors.colOutlineVariant
                Rectangle {
                    width: Math.max(parent.height, parent.width * seek.shown)
                    height: parent.height
                    radius: height / 2
                    color: Appearance.colors.colPrimary
                }
                Rectangle {
                    visible: seek.known && (MprisController.activePlayer?.canSeek ?? false)
                    width: 14 * root.s
                    height: width
                    radius: width / 2
                    x: track.width * seek.shown - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: Appearance.colors.colPrimary
                }
            }
            MouseArea {
                id: seekArea
                anchors.fill: parent
                enabled: seek.known && (MprisController.activePlayer?.canSeek ?? false)
                preventStealing: true
                property real at: 0
                function follow(mouse) { at = Math.max(0, Math.min(1, (mouse.x - track.x) / track.width)); }
                onPressed: mouse => follow(mouse)
                onPositionChanged: mouse => follow(mouse)
                onReleased: { const p = MprisController.activePlayer; if (p) { p.position = at * p.length; AppSleep.wake(); } }
            }
        }
    }
}
