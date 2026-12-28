pragma ComponentBehavior: Bound
import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Wayland

/**
 * Screenshot gallery: the screenshots folder as a grid; tap one to view it full size
 * (ScreenshotViewer), with what can be done with it below.
 * Opened from the drawer, the dock button, the preview after a screenshot or
 * `quickshell -c nandoroid ipc call screenshots toggle`.
 * Escape (the phone's back gesture) closes the full-size view first, then the gallery.
 */
PanelWindow {
    id: root

    readonly property real s: Appearance.effectiveScale
    property bool viewing: false
    property var pictures: [] // [{ path, url, time }], the newest first

    function clock(when): string {
        const style = Config.ready ? Config.options.time?.timeStyle ?? "24H" : "24H";
        return Qt.formatTime(when, style === "24H" ? "HH:mm" : style === "12H_PM" ? "hh:mm AP" : "hh:mm ap");
    }

    function dismiss() {
        if (viewing) viewing = false;
        else GlobalStates.screenshotGalleryOpen = false;
    }

    function open(index: int): void {
        viewer.index = index;
        viewer.rest();
        root.viewing = true;
    }
    // The picture stays when the folder changes around it. When it is gone itself, the one
    // that has taken its place is shown.
    function read(): void {
        const path = viewer.current?.path ?? "", list = [];
        for (let i = 0; i < shots.count; i++)
            list.push({ path: shots.get(i, "filePath"), url: shots.get(i, "fileUrl"), time: shots.get(i, "fileModified") });
        const at = list.findIndex(p => p.path === path);
        const index = at >= 0 ? at : Math.max(0, Math.min(viewer.index, list.length - 1));
        // the index first when it goes down, the list first when it goes up: it is never past the end
        if (index < viewer.index) viewer.index = index;
        root.pictures = list;
        viewer.index = index;
        if (at < 0) viewer.rest();
        if (list.length === 0) root.viewing = false;
        root.showAsked();
    }
    // opened from the preview: with that picture at once
    function showAsked(): void {
        if (GlobalStates.screenshotAsked === "" || !root.visible) return;
        const at = root.pictures.findIndex(p => p.path === GlobalStates.screenshotAsked);
        if (at < 0) return; // the folder has not noticed it yet
        GlobalStates.screenshotAsked = "";
        root.open(at);
    }

    visible: GlobalStates.screenshotGalleryOpen
    onVisibleChanged: {
        viewing = false;
        if (visible) {
            Share.look();
            root.showAsked();
        } else GlobalStates.screenshotAsked = "";
    }
    onViewingChanged: GlobalStates.screenshotShown = viewing
    Connections {
        target: GlobalStates
        function onScreenshotShownChanged() { if (!GlobalStates.screenshotShown) root.viewing = false; }
        function onScreenshotAskedChanged() { root.showAsked(); }
    }
    Binding { target: GlobalStates; property: "bottomBarInset"; value: root.visible && root.viewing && bars.shown ? actions.height : 0 }

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "nandoroid:screenshots"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colLayer0
    }

    // Keyboard focus target: Escape is delivered here while the gallery is open
    Item {
        anchors.fill: parent
        focus: root.visible
        Keys.onEscapePressed: root.dismiss()
    }

    FolderListModel {
        id: shots
        folder: "file://" + Screenshot.folder.split("/").map(encodeURIComponent).join("/")
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        sortField: FolderListModel.Time // the newest first
        onStatusChanged: if (status === FolderListModel.Ready) reader.restart()
        onCountChanged: reader.restart()
        onDataChanged: reader.restart()
    }
    Timer { id: reader; interval: 0; onTriggered: root.read() }

    // ── All of them ──
    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 56 * root.s

        StyledText {
            anchors.left: parent.left
            anchors.leftMargin: 16 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: I18nService.tr("Screenshots")
            color: Appearance.colors.colOnLayer0
            font.pixelSize: Appearance.font.pixelSize.larger
        }

        MaterialSymbol {
            id: closeIcon
            anchors.right: parent.right
            anchors.rightMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: "close"
            iconSize: 26 * root.s
            color: Appearance.colors.colOnLayer0

            MouseArea {
                anchors.fill: parent
                anchors.margins: -12 * root.s
                onClicked: root.dismiss()
            }
        }
    }

    GridView {
        id: grid
        anchors.fill: parent
        anchors.topMargin: header.height + 8 * root.s
        anchors.margins: 8 * root.s
        clip: true
        cellWidth: width / (PhoneConfig.enabled ? 3 : 5)
        cellHeight: cellWidth
        model: shots

        delegate: Item {
            id: cell
            required property string fileUrl
            required property int index

            width: grid.cellWidth
            height: grid.cellHeight

            Image {
                anchors.fill: parent
                anchors.margins: 4 * root.s
                source: cell.fileUrl
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 360 * root.s
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.open(cell.index)
            }
        }
    }

    StyledText {
        visible: shots.count === 0
        anchors.centerIn: parent
        text: I18nService.tr("No screenshots yet")
        color: Appearance.colors.colOnLayer0
        font.pixelSize: Appearance.font.pixelSize.normal
    }

    // ── One of them ──
    Item {
        id: view
        anchors.fill: parent
        visible: root.viewing

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: viewer.presence
            // the grid below gets nothing
            MouseArea { anchors.fill: parent; preventStealing: true }
        }

        ScreenshotViewer {
            id: viewer
            anchors.fill: parent
            pictures: root.pictures
            active: root.viewing
            topInset: 60 * root.s
            bottomInset: actions.height
            onDismissed: root.viewing = false
        }

        Item {
            id: bars
            // out of the way of a zoomed picture, and of one that is being put away
            readonly property bool shown: !viewer.zoomed && viewer.presence > 0.97
            anchors.fill: parent
            opacity: shown ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150 } }

            // left and right of the camera
            PhoneRoundButtonLight {
                id: backButton
                anchors { left: parent.left; top: parent.top; leftMargin: 4 * root.s; topMargin: 6 * root.s }
                symbol: "arrow_back"
                onClicked: root.dismiss()
            }
            StyledText {
                anchors { left: backButton.right; verticalCenter: backButton.verticalCenter; leftMargin: 4 * root.s }
                width: root.width / 2 - 24 * root.s - x
                text: viewer.current ? I18nService.date(viewer.current.time, "d MMMM, ") + root.clock(viewer.current.time) : ""
                elide: Text.ElideRight
                color: "white"
            }
            StyledText {
                anchors { right: parent.right; verticalCenter: backButton.verticalCenter; rightMargin: 20 * root.s }
                text: I18nService.tr("%1 of %2").arg(viewer.index + 1).arg(root.pictures.length)
                color: "#b3ffffff"
            }

            RowLayout {
                id: actions
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8 * root.s; rightMargin: 8 * root.s }
                height: 104 * root.s
                spacing: 0
                uniformCellSizes: true

                Action { symbol: "share"; name: I18nService.tr("Share"); onClicked: Share.show(viewer.current.path) }
                Action {
                    symbol: "edit"
                    name: I18nService.tr("Edit")
                    onClicked: {
                        // the editor's window is below this one
                        if (Share.editor !== "") GlobalStates.screenshotGalleryOpen = false;
                        Screenshot.edit(viewer.current.path);
                    }
                }
                Action {
                    symbol: "content_copy"
                    name: I18nService.tr("Copy")
                    onClicked: {
                        Screenshot.copy(viewer.current.path);
                        SnackbarService.show(I18nService.tr("Image copied to clipboard"));
                    }
                }
                Action { symbol: "delete"; name: I18nService.tr("Delete"); onClicked: Screenshot.remove(viewer.current.path) }
            }
        }
    }

    component PhoneRoundButtonLight: RippleButton {
        id: round
        property string symbol
        implicitWidth: 48 * root.s
        implicitHeight: 48 * root.s
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus
        colBackground: "transparent"
        colRipple: "#33ffffff"
        MaterialSymbol { anchors.centerIn: parent; text: round.symbol; iconSize: 24 * root.s; color: "white" }
    }

    component Action: RippleButton {
        id: action
        property string symbol
        property string name
        enabled: viewer.current !== null
        Layout.fillWidth: true
        implicitHeight: 64 * root.s
        Layout.bottomMargin: 20 * root.s // the edge is for the swipe home
        buttonRadius: Appearance.rounding.normal
        focusPolicy: Qt.NoFocus
        colBackground: "transparent"
        colRipple: "#33ffffff"
        contentItem: Column {
            spacing: 4 * root.s
            MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: action.symbol; iconSize: 24 * root.s; color: "white" }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: action.name
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                color: "white"
            }
        }
    }
}
