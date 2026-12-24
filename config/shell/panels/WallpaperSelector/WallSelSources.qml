pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"

/** Where the wallpapers come from: folders, favourites, the net. One row that scrolls sideways. */
ListView {
    id: root

    property Item mainSelector
    property var customFolders: []

    readonly property real s: Appearance.effectiveScale
    readonly property bool liveAvailable: WallpaperEngineService.isInstalled || MpvpaperService.isInstalled
    readonly property string folder: mainSelector.normalizePath(Wallpapers.directory)
    // a folder reached some other way (IPC, an older version) gets a chip of its own
    readonly property var folders: {
        const list = [
            { name: I18nService.tr("Wallpapers"), icon: "wallpaper", path: root.mainSelector.normalizePath(Directories.home) + "/Pictures/Wallpapers" },
            { name: I18nService.tr("Pictures"), icon: "image", path: root.mainSelector.normalizePath(Directories.pictures) }
        ].concat(root.customFolders.map(path => ({ name: root.baseName(path), icon: "folder", path: root.mainSelector.normalizePath(path), custom: path })));
        if (!list.some(f => f.path === root.folder)) list.push({ name: root.baseName(root.folder), icon: "folder", path: root.folder });
        return list;
    }

    function baseName(path) { return root.mainSelector.normalizePath(path).split("/").pop() || "/"; }
    function forget(path) {
        const background = Config.options.appearance.background;
        background.customFolders = (background.customFolders || []).filter(p => p !== path);
    }

    implicitHeight: 40 * s
    orientation: ListView.Horizontal
    spacing: 8 * s
    boundsBehavior: Flickable.StopAtBounds

    currentIndex: model.findIndex(m => m.mode === root.mainSelector.mode && (m.mode !== "local" || m.path === root.folder))
    highlightFollowsCurrentItem: true
    highlightMoveDuration: 200
    preferredHighlightBegin: 14 * s
    preferredHighlightEnd: width - 14 * s
    highlightRangeMode: ListView.ApplyRange

    model: root.folders.map(f => Object.assign({ mode: "local" }, f)).concat(
        [{ mode: "fav", name: I18nService.tr("Favourites"), icon: "favorite" }],
        [{ mode: "online", name: I18nService.tr("Online"), icon: "public" }],
        root.liveAvailable && GlobalStates.wallpaperSelectorTarget === "desktop" && !GameMode.active
            ? [{ mode: "live", name: I18nService.tr("Live"), icon: "movie" }] : [],
        [{ mode: "add", name: I18nService.tr("Add folder"), icon: "add" }])

    delegate: RippleButton {
        id: chip
        required property var modelData
        readonly property bool current: ListView.isCurrentItem
        readonly property color ink: current ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer1

        implicitWidth: row.implicitWidth + 28 * root.s
        implicitHeight: 40 * root.s
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus
        colBackground: current ? Appearance.m3colors.m3secondaryContainer : Appearance.colors.colLayer2
        onClicked: {
            if (modelData.mode === "add") return Wallpapers.browseFolder();
            root.mainSelector.switchMode(modelData.mode);
            if (modelData.mode === "local") Wallpapers.directory = "file://" + modelData.path;
        }

        contentItem: Item {
            Row {
                id: row
                anchors.centerIn: parent
                spacing: 8 * root.s
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.modelData.icon
                    fill: chip.current ? 1 : 0
                    iconSize: 20 * root.s
                    color: chip.ink
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.modelData.name
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: chip.ink
                }
                // a folder the user added goes away again; the files in it stay
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: chip.current && !!chip.modelData.custom
                    text: "close"
                    iconSize: 20 * root.s
                    color: chip.ink
                    MouseArea {
                        anchors { fill: parent; margins: -10 * root.s }
                        onClicked: {
                            root.forget(chip.modelData.custom);
                            Wallpapers.directory = "file://" + root.folders[0].path;
                        }
                    }
                }
            }
        }
    }
}
