import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import "../../../core"
import "../../../services"
import "../../../widgets"

/** What is playing: cover, title, and buttons big enough for a thumb. */
Rectangle {
    id: root

    // tall: cover above the text, for a square module
    property bool tall: false
    readonly property bool active: MprisController.activePlayer !== null
    readonly property real s: Appearance.effectiveScale

    implicitHeight: 80 * s
    radius: 28 * s
    color: Appearance.colors.colLayer3

    component Control: QsRoundButton {
        filled: false
        implicitWidth: 44 * root.s
        enabled: root.active
    }
    component Cover: Rectangle {
        radius: 14 * root.s
        color: Appearance.colors.colSecondaryContainer
        MaterialSymbol {
            anchors.centerIn: parent
            text: "music_note"
            iconSize: 24 * root.s
            color: Appearance.colors.colOnSecondaryContainer
        }
        Image {
            id: art
            anchors.fill: parent
            source: MprisController.displayedArtFilePath
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(192, 192)
            visible: false
        }
        Rectangle { id: artMask; anchors.fill: parent; radius: parent.radius; visible: false }
        OpacityMask { anchors.fill: parent; source: art; maskSource: artMask; visible: art.status === Image.Ready }
    }
    component Titles: ColumnLayout {
        spacing: 0
        StyledText {
            Layout.fillWidth: true
            text: root.active ? MprisController.trackTitle : I18nService.tr("Nothing is playing")
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer3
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

    RowLayout {
        visible: !root.tall
        anchors.fill: parent
        anchors.margins: 12 * root.s
        spacing: 12 * root.s
        Cover { Layout.preferredWidth: 56 * root.s; Layout.preferredHeight: 56 * root.s }
        Titles { Layout.fillWidth: true }
        Control { symbol: "skip_previous"; onClicked: MprisController.previous() }
        Control { symbol: MprisController.isPlaying ? "pause" : "play_arrow"; onClicked: MprisController.togglePlaying() }
        Control { symbol: "skip_next"; onClicked: MprisController.next() }
    }

    ColumnLayout {
        visible: root.tall
        anchors.fill: parent
        anchors.margins: 14 * root.s
        spacing: 8 * root.s
        RowLayout {
            Layout.fillWidth: true
            spacing: 12 * root.s
            Cover { Layout.preferredWidth: 52 * root.s; Layout.preferredHeight: 52 * root.s }
            Titles { Layout.fillWidth: true }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8 * root.s
            Control { symbol: "skip_previous"; onClicked: MprisController.previous() }
            Control { symbol: MprisController.isPlaying ? "pause" : "play_arrow"; onClicked: MprisController.togglePlaying() }
            Control { symbol: "skip_next"; onClicked: MprisController.next() }
        }
    }
}
