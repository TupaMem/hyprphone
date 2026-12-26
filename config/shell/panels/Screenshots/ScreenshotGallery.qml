import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Wayland

/**
 * Screenshot gallery: the screenshots folder as a grid; tap one to view it full size.
 * Opened from the dock button or `quickshell -c nandoroid ipc call screenshots toggle`.
 * Escape (the phone's back gesture) closes the full-size view first, then the gallery.
 */
PanelWindow {
    id: root

    readonly property string folder: Functions.FileUtils.trimFileProtocol(Config.ready ? Config.options.screenshot.savePath : "")
    property string viewing: "" // file URL shown full size; "" shows the grid

    function dismiss() {
        if (viewing !== "") viewing = "";
        else GlobalStates.screenshotGalleryOpen = false;
    }

    visible: GlobalStates.screenshotGalleryOpen
    onVisibleChanged: viewing = ""
    onViewingChanged: GlobalStates.screenshotShown = viewing !== ""
    Connections {
        target: GlobalStates
        function onScreenshotShownChanged() { if (!GlobalStates.screenshotShown) root.viewing = ""; }
    }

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
        folder: "file://" + root.folder
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        sortField: FolderListModel.Time // the newest first
    }

    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 56 * Appearance.effectiveScale

        StyledText {
            anchors.left: parent.left
            anchors.leftMargin: 16 * Appearance.effectiveScale
            anchors.verticalCenter: parent.verticalCenter
            text: I18nService.tr("Screenshots")
            color: Appearance.colors.colOnLayer0
            font.pixelSize: 20 * Appearance.effectiveScale
        }

        MaterialSymbol {
            id: closeIcon
            anchors.right: parent.right
            anchors.rightMargin: 12 * Appearance.effectiveScale
            anchors.verticalCenter: parent.verticalCenter
            text: "close"
            iconSize: 26 * Appearance.effectiveScale
            color: Appearance.colors.colOnLayer0

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8 * Appearance.effectiveScale
                onClicked: root.dismiss()
            }
        }
    }

    GridView {
        id: grid
        visible: root.viewing === ""
        anchors.fill: parent
        anchors.topMargin: header.height + 8 * Appearance.effectiveScale
        anchors.margins: 8 * Appearance.effectiveScale
        clip: true
        cellWidth: width / (PhoneConfig.enabled ? 3 : 5)
        cellHeight: cellWidth
        model: shots

        delegate: Item {
            id: cell
            required property string fileUrl

            width: grid.cellWidth
            height: grid.cellHeight

            Image {
                anchors.fill: parent
                anchors.margins: 4 * Appearance.effectiveScale
                source: cell.fileUrl
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 360 * Appearance.effectiveScale
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.viewing = cell.fileUrl
            }
        }
    }

    StyledText {
        visible: root.viewing === "" && shots.count === 0
        anchors.centerIn: parent
        text: I18nService.tr("No screenshots yet")
        color: Appearance.colors.colOnLayer0
        font.pixelSize: 16 * Appearance.effectiveScale
    }

    Image {
        visible: root.viewing !== ""
        anchors.fill: parent
        anchors.topMargin: header.height
        source: root.viewing
        asynchronous: true
        fillMode: Image.PreserveAspectFit

        MouseArea {
            anchors.fill: parent
            onClicked: root.viewing = ""
        }
    }
}
