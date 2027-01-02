import QtQuick
import Quickshell.Widgets

// panels/Recents/WindowPicture.qml for the cloud render (motion.sh): a PNG taken beforehand
// instead of Hyprland's live capture, with the same properties.
Item {
    id: root
    required property var windowData
    property real cornerRadius: 0
    property bool wanted: true
    property bool live: true
    readonly property bool hasContent: picture.status === Image.Ready

    ClippingRectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: "transparent"
        Image {
            id: picture
            anchors.fill: parent
            asynchronous: true
            // the shell starts before the pictures are taken
            property int tries: 0
            source: root.wanted && root.windowData && tries >= 0 ? `file:///tmp/pictures/${root.windowData.address}.png?${tries}` : ""
            Timer { interval: 1000; repeat: true; running: picture.status === Image.Error; onTriggered: picture.tries++ }
        }
    }
}
