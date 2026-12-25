import QtQuick

// Quickshell's ScreencopyView in panels/Recents for the cloud: a PNG taken beforehand
// instead of Hyprland's live capture. `captureSource` is the window's address here.
Item {
    id: root
    property string captureSource
    property bool live
    readonly property bool hasContent: picture.status === Image.Ready
    Image {
        id: picture
        anchors.fill: parent
        asynchronous: true
        source: root.captureSource ? `file:///tmp/pictures/${root.captureSource}.png` : ""
    }
}
