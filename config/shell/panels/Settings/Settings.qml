pragma ComponentBehavior: Bound
import "../../core"
import "../../services"
import "../../widgets"
import "../../widgets/phone"
import "pages/Network"
import "pages/Bluetooth"
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell

/**
 * Settings: a list of pages; a tap opens the page over the whole window, Back goes one step
 * back: the open list, the details of a network, a view inside a page (its back()), the
 * page, the search, the window. The pages are in services/SettingsPages.qml.
 */
Scope {
    id: root

    property bool pageOpen: false
    readonly property var page: SettingsPages.list[GlobalStates.settingsPageIndex]
    property var pageItem: null // the page itself, once it is made
    readonly property real s: Appearance.effectiveScale

    // Opens a page; `name`, a title in English, goes to that row or section of it
    function openPage(index: int, name: string): void {
        SettingsPages.picking = null;
        if (index !== SettingsPages.indexOf("network")) GlobalStates.closeNetworkDetails();
        if (index !== SettingsPages.indexOf("bluetooth")) GlobalStates.closeBluetoothDetails();
        GlobalStates.settingsPageIndex = index;
        root.pageOpen = true;
        SearchRegistry.currentSearch = "";
        if (root.pageItem?.contentY > 0) root.pageItem.contentY = 0;
        if (name) Qt.callLater(() => SearchRegistry.currentSearch = name);
    }
    function back(): void {
        if (SettingsPages.picking) SettingsPages.picking = null;
        else if (GlobalStates.networkDetailsTarget) GlobalStates.closeNetworkDetails();
        else if (GlobalStates.bluetoothDetailsTarget) GlobalStates.closeBluetoothDetails();
        else if (root.pageOpen) {
            if (typeof root.pageItem?.back !== "function" || !root.pageItem.back()) root.pageOpen = false;
        } else if (search.text !== "" || search.input.activeFocus) root.endSearch();
        else GlobalStates.settingsOpen = false;
    }
    function endSearch(): void {
        search.text = "";
        search.input.focus = false;
        content.forceActiveFocus();
    }

    // The launcher, a tile or a notification asked for a page, perhaps before this was there
    function takeJump(): void {
        const jump = SearchRegistry.pendingJump;
        if (jump?.pageIndex === undefined) return;
        SearchRegistry.pendingJump = null;
        root.openPage(jump.pageIndex, jump.query ?? "");
    }
    Component.onCompleted: takeJump()
    Connections {
        target: SearchRegistry
        function onPendingJumpChanged() { root.takeJump(); }
    }
    Connections {
        target: GlobalStates
        function onSettingsOpenChanged() {
            if (GlobalStates.settingsOpen) return;
            GlobalStates.settingsBluetoothPairMode = false;
            GlobalStates.closeNetworkDetails();
            GlobalStates.closeNetworkPassword();
            GlobalStates.closeBluetoothDetails();
            SettingsPages.picking = null;
            SearchRegistry.currentSearch = "";
            root.endSearch();
            root.pageOpen = false;
            list.contentY = 0;
        }
    }

    // from the list (0) to the page (1000)
    Spring { id: turn; response: 0.36; give: 0 }
    onPageOpenChanged: {
        const at = root.pageOpen ? 1000 : 0;
        if (settingsWindow.visible) turn.glideTo(at);
        else turn.jump(at);
    }

    FloatingWindow {
        id: settingsWindow
        visible: GlobalStates.settingsOpen
        title: "Settings"

        readonly property var screen: Quickshell.screens[0]
        color: "transparent"
        // the whole screen below the status bar
        implicitWidth: screen.width
        implicitHeight: screen.height - Appearance.sizes.statusBarHeightCurrent

        onVisibleChanged: if (!visible) GlobalStates.settingsOpen = false
        Component.onCompleted: MaterialThemeLoader.reapplyTheme()

        Rectangle {
            id: content
            anchors.fill: parent
            focus: visible
            // Back, the swipe from the side, comes as Escape
            Keys.onEscapePressed: root.back()
            color: Appearance.colors.colLayer0
            radius: Appearance.rounding.panel
            clip: true

            readonly property bool detailsOpen: netDetails.visible || btDetails.visible
            readonly property real p: turn.value / 1000

            // ── The list ──
            Item {
                width: parent.width
                height: parent.height
                x: -0.2 * width * content.p
                opacity: 1 - Math.min(1, 1.6 * content.p)
                visible: opacity > 0
                enabled: !root.pageOpen

                RowLayout {
                    id: listHeader
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 * root.s }
                    spacing: 8 * root.s

                    RippleButton {
                        implicitWidth: 48 * root.s
                        implicitHeight: 48 * root.s
                        buttonRadius: height / 2
                        focusPolicy: Qt.NoFocus
                        colBackground: Appearance.colors.colLayer1
                        onClicked: search.text !== "" || search.input.activeFocus ? root.endSearch() : root.openPage(SettingsPages.indexOf("profile"), "")

                        readonly property bool searching: search.text !== "" || search.input.activeFocus
                        Image {
                            id: picture
                            anchors.fill: parent
                            source: {
                                const own = Config.options.profile.avatarPicture || Config.options.bar.avatar_path;
                                return own ? "file://" + own : SystemInfo.userAvatarValid ? "file://" + SystemInfo.userAvatarPath : "";
                            }
                            sourceSize: Qt.size(96 * root.s, 96 * root.s)
                            fillMode: Image.PreserveAspectCrop
                            visible: false
                        }
                        Rectangle { id: round; anchors.fill: parent; radius: width / 2; visible: false }
                        OpacityMask {
                            anchors.fill: parent
                            source: picture
                            maskSource: round
                            visible: picture.status === Image.Ready && !parent.searching
                        }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: picture.status !== Image.Ready || parent.searching
                            text: parent.searching ? "arrow_back" : "person"
                            iconSize: 24 * root.s
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                    StyledTextInput {
                        id: search
                        Layout.fillWidth: true
                        Layout.preferredHeight: 52 * root.s
                        inputRadius: 26
                        backgroundColor: Appearance.colors.colLayer1
                        placeholder: I18nService.tr("Search settings")
                        placeholderColor: Appearance.colors.colSubtext
                        // Enter goes to the first one
                        onAccepted: if (list.results.length > 0) list.chosen(list.results[0].pageIndex, list.results[0].matchedString)
                    }
                    PhoneRoundButton {
                        symbol: "close"
                        filled: false
                        onClicked: search.text !== "" ? search.text = "" : GlobalStates.settingsOpen = false
                    }
                }
                SettingsList {
                    id: list
                    anchors { left: parent.left; right: parent.right; top: listHeader.bottom; bottom: parent.bottom; margins: 16 * root.s; rightMargin: 6 * root.s; bottomMargin: 0 }
                    query: search.text
                    onChosen: (index, name) => {
                        search.input.focus = false;
                        content.forceActiveFocus();
                        root.openPage(index, name);
                    }
                }
            }

            // ── The page ──
            Item {
                width: parent.width
                height: parent.height
                x: 0.35 * width * (1 - content.p)
                // under the details it is out of sight, not hidden: a hidden page starts afresh
                opacity: content.detailsOpen ? 0 : Math.max(0, Math.min(1, 1.6 * content.p - 0.3))
                visible: content.p > 0
                enabled: root.pageOpen && !content.detailsOpen

                RowLayout {
                    id: pageHeader
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 * root.s }
                    spacing: 8 * root.s
                    PhoneRoundButton { symbol: "arrow_back"; filled: false; onClicked: root.back() }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.pageItem?.title || root.page.name
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.huge
                        font.family: Appearance.font.family.title
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    PhoneRoundButton {
                        symbol: "search"
                        filled: false
                        onClicked: { root.pageOpen = false; search.input.forceActiveFocus(); }
                    }
                }
                // A page is made when it is first opened and kept, so that it opens at once later
                Repeater {
                    model: SettingsPages.list
                    Loader {
                        id: loader
                        required property var modelData
                        required property int index
                        readonly property var mine: current ? item : null
                        onMineChanged: if (mine) root.pageItem = mine
                        readonly property bool current: GlobalStates.settingsPageIndex === index
                        parent: pageHeader.parent
                        anchors { left: parent.left; right: parent.right; top: pageHeader.bottom; bottom: parent.bottom; margins: 16 * root.s; rightMargin: 6 * root.s; bottomMargin: 0 }
                        readonly property bool wanted: current && root.pageOpen && Config.ready
                        onWantedChanged: if (wanted) active = true
                        active: false
                        source: "pages/" + modelData.component
                        visible: current
                        enabled: current
                        StyledText {
                            visible: loader.status === Loader.Error
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: I18nService.tr("Error loading page: %1").arg(loader.source)
                            color: Appearance.colors.colError
                        }
                    }
                }
            }

            // A network or a device, over its page
            RowLayout {
                anchors { fill: parent; margins: 12 * root.s }
                NetworkDetailsSidebar {
                    id: netDetails
                    Layout.fillWidth: true
                    network: GlobalStates.networkDetailsTarget
                    onClosed: GlobalStates.closeNetworkDetails()
                }
                BluetoothDeviceDetailsSidebar {
                    id: btDetails
                    Layout.fillWidth: true
                    device: GlobalStates.bluetoothDetailsTarget
                    onClosed: GlobalStates.closeBluetoothDetails()
                }
            }

            SettingPicker { anchors.fill: parent }
        }
    }
}
