import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"
import QtQuick
import QtQuick.Layouts
import Quickshell

Rectangle {
    id: root

    // Explicitly set as classic launcher
    readonly property bool isSpotlight: false
    readonly property var resultsProxy: LauncherSearch.results
    property int selectedIndex: 0
    // Fixed to 9 to match the precise width in Launcher.qml
    // hyprphone: 4 columns on phone so the grid fits portrait width
    readonly property int gridColumns: PhoneConfig.enabled ? PhoneConfig.launcherColumns : 9
    property bool isKeyboardNavigation: false
    property alias emojiColumns: emojiContent.emojiColumns
    property alias emojiView: emojiContent.emojiView
    readonly property bool hasQuery: LauncherSearch.query !== ""

    function emojiNavigate(dx, dy) {
        return emojiContent.emojiNavigate(dx, dy);
    }
    function wallNavigate(dx, dy) {
        return wallContent.wallNavigate(dx, dy);
    }
    readonly property int wallColumns: 4

    function executeSelected() {
        if (LauncherSearch.isWallMode) {
            if (root.resultsProxy && root.resultsProxy.length > 0 && selectedIndex >= 0 && selectedIndex < root.resultsProxy.length) {
                const sel = root.resultsProxy[selectedIndex];
                sel.execute();
                if (!sel.keepOpen) GlobalStates.launcherOpen = false;
            }
            return;
        }
        if (LauncherSearch.isEmojiMode) {
            const flat = root.emojiView.flat;
            if (flat && flat.length > 0 && selectedIndex >= 0 && selectedIndex < flat.length) {
                LauncherSearch.useEmoji(flat[selectedIndex]);
                GlobalStates.launcherOpen = false;
            }
            return ;
        }
        if (root.resultsProxy && root.resultsProxy.length > 0 && selectedIndex >= 0 && selectedIndex < root.resultsProxy.length) {
            root.resultsProxy[selectedIndex].execute();
            GlobalStates.launcherOpen = false;
        }
    }

    color: Appearance.colors.colLayer1
    radius: 32 * Appearance.effectiveScale
    bottomLeftRadius: 0
    bottomRightRadius: 0
    onSelectedIndexChanged: {
        // Handled by LauncherEmojiContent

        if (!GlobalStates.launcherOpen)
            return ;

        if (LauncherSearch.isEmojiMode)
            return ;

        if (root.hasQuery) {
            if (LauncherSearch._pendingDeleteRaws.length === 0) {
                if (isKeyboardNavigation)
                    pluginList.positionViewAtIndex(selectedIndex, ListView.Contain);
            }
            if (pluginList.count > 0 && selectedIndex >= pluginList.count - 5)
                Qt.callLater(() => {
                return pluginList.loadMoreKeepingPosition();
            });

        } else {
            // Only auto-scroll for keyboard to prevent jumping when mouse hovers partially visible items
            if (isKeyboardNavigation) {
                if (selectedIndex >= gridColumns)
                    appGrid.positionViewAtIndex(selectedIndex, GridView.Contain);
                else if (selectedIndex >= 0 && selectedIndex < gridColumns)
                    appGrid.contentY = 0;
            }
        }
    }

    StyledRectangularShadow {
        target: root
        radius: root.radius
        color: Functions.ColorUtils.applyAlpha(Appearance.colors.colShadow, 0.2)
        z: -1
    }

    Connections {
        function onQueryChanged() {
            root.selectedIndex = 0;
        }
        function onClipboardHistoryChanged() {
            if (!LauncherSearch.isClipboardMode) return;
            if (!root.resultsProxy) return;
            if (root.resultsProxy.length === 0) root.selectedIndex = 0;
            else if (root.selectedIndex >= root.resultsProxy.length) root.selectedIndex = root.resultsProxy.length - 1;
            if (LauncherSearch._pendingDeleteRaws.length > 0) {
                const maxY = Math.max(0, pluginList.contentHeight - pluginList.height);
                const targetY = Math.min(pluginList._stableY, maxY);
                pluginList.contentY = targetY;
                Qt.callLater(() => pluginList.contentY = targetY);
            } else {
                Qt.callLater(() => {
                    if (pluginList.count > 0) pluginList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                });
            }
        }
        target: LauncherSearch
    }

    Connections {
        function onEffectiveScaleChanged() {
            // Force layout update when scale changes to fix grid column calculation lag
            Qt.callLater(() => {
                if (appGrid.visible)
                    appGrid.forceLayout();

            });
        }

        target: Appearance
    }

    Connections {
        function onLauncherOpenChanged() {
            if (GlobalStates.launcherOpen) {
                root.selectedIndex = 0;
                // Force scroll to top immediately and after a tiny delay to be sure
                appGrid.contentY = 0;
                appGrid.positionViewAtIndex(0, GridView.Beginning);
                Qt.callLater(() => {
                    appGrid.contentY = 0;
                    appGrid.positionViewAtIndex(0, GridView.Beginning);
                });
            } else {
                root.selectedIndex = 0;
            }
        }

        target: GlobalStates
    }

    // hyprphone: swipe down to close, like Android's app drawer. It starts only from
    // the top of the list: pulling the app grid or the results past their top edge (or
    // dragging the handle / margins) moves the whole drawer with the finger. A flick down
    // closes it however short, as does letting go past closeThreshold; anything less
    // springs back. Launcher.qml decides, with the same rules as the swipe up.
    readonly property real closeThreshold: 110 * Appearance.effectiveScale
    // A list past its edge moves only about a third as far as the finger (Qt's drag
    // resistance); pullGain scales that back so the drawer keeps up with the finger.
    readonly property real pullGain: 2.2
    // only a drag that starts with the list already at its top pulls the drawer;
    // one that scrolls up to the top just stops there
    property bool _gridFromTop: false
    property bool _listFromTop: false
    readonly property real _gridOver: (PhoneConfig.enabled && _gridFromTop && appGrid.visible && appGrid.dragging && appGrid.verticalOvershoot < 0) ? -appGrid.verticalOvershoot : 0
    readonly property real _listOver: (PhoneConfig.enabled && _listFromTop && pluginList.visible && pluginList.dragging && pluginList.verticalOvershoot < 0) ? -pluginList.verticalOvershoot : 0
    readonly property real _gridPull: _gridOver * pullGain
    readonly property real _listPull: _listOver * pullGain
    property real _areaPull: 0
    readonly property bool pulling: appGrid.dragging || pluginList.dragging || sheetDrag.pressed
    readonly property real _pull: Math.max(_gridPull, _listPull, _areaPull)
    // what the drawer is moved down by; eases back when a pull is let go short
    property real pullOffset: _pull
    Behavior on pullOffset {
        enabled: !root.pulling
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }
    // The pull's speed, so a flick closes the drawer however short it was, and the drawer
    // settles at the finger's speed (see Launcher.qml). In screens per second, down.
    signal pullReleased(real amount, real speed)
    property real _pullV: 0
    property real _lastPull: 0
    property real _lastPullAt: 0
    on_PullChanged: {
        const now = Date.now(), dt = now - _lastPullAt;
        if (pulling && _lastPullAt > 0 && dt > 0 && dt < 200)
            _pullV = 0.5 * _pullV + 0.5 * (_pull - _lastPull) / dt;
        else
            _pullV = 0;
        _lastPull = _pull;
        _lastPullAt = now;
    }
    onPullingChanged: if (pulling) { _pullV = 0; _lastPullAt = 0; }
    function finishPull(amount) {
        if (!PhoneConfig.enabled) return;
        // a finger that rested before lifting has no speed left
        const v = Date.now() - root._lastPullAt > 80 ? 0 : root._pullV;
        const h = Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1000;
        root.pullReleased(amount, v * 1000 / h);
    }
    // the list's own overshoot already moves its icons down; cancel it so they
    // move once, with the drawer
    Translate { id: gridPullCounter; y: -root._gridOver }
    Translate { id: listPullCounter; y: -root._listOver }

    // hyprphone: a tap anywhere on the drawer that no control takes (the padding around
    // the search field, the gaps in the grid) must not reach the close-on-outside-tap area
    // behind it, which closed the drawer when the search pill was tapped off its text line.
    // The same area takes the swipe down from the handle and the margins.
    MouseArea {
        id: sheetDrag
        anchors.fill: parent
        z: -1
        property real startY: 0
        onPressed: (mouse) => { startY = mapToItem(null, mouse.x, mouse.y).y; }
        onPositionChanged: (mouse) => {
            if (PhoneConfig.enabled)
                root._areaPull = Math.max(0, mapToItem(null, mouse.x, mouse.y).y - startY);
        }
        onReleased: {
            root.finishPull(root._areaPull);
            root._areaPull = 0;
        }
        onCanceled: root._areaPull = 0
        onClicked: {}
    }

    // hyprphone: drawer handle, like Android's app drawer
    Rectangle {
        visible: PhoneConfig.enabled
        anchors.top: parent.top
        anchors.topMargin: 10 * Appearance.effectiveScale
        anchors.horizontalCenter: parent.horizontalCenter
        width: 36 * Appearance.effectiveScale
        height: 4 * Appearance.effectiveScale
        radius: height / 2
        color: Appearance.colors.colSubtext
        opacity: 0.6
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: (PhoneConfig.enabled ? 16 : 24) * Appearance.effectiveScale
        anchors.topMargin: (PhoneConfig.enabled ? 28 : 24) * Appearance.effectiveScale
        spacing: 16 * Appearance.effectiveScale

        LauncherSearchField {
            id: searchField

            Layout.fillWidth: true
            launcherContent: root
        }

        // ── Category Switcher ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 36 * Appearance.effectiveScale
            visible: !root.hasQuery && !LauncherSearch.isEmojiMode && Config.ready && Config.options.search && Config.options.search.enableGrouping

            ListView {
                id: categoryList

                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: 8 * Appearance.effectiveScale
                model: LauncherSearch.categories
                boundsBehavior: Flickable.StopAtBounds

                delegate: RippleButton {
                    height: 36 * Appearance.effectiveScale
                    implicitWidth: catText.implicitWidth + 32 * Appearance.effectiveScale
                    buttonRadius: 18 * Appearance.effectiveScale
                    colBackground: LauncherSearch.selectedCategory === modelData ? Appearance.m3colors.m3primary : Appearance.m3colors.m3surfaceContainerHigh
                    colRipple: Appearance.m3colors.m3onPrimary
                    onClicked: {
                        LauncherSearch.selectedCategory = modelData;
                        root.selectedIndex = 0;
                    }

                    StyledText {
                        id: catText

                        anchors.centerIn: parent
                        text: I18nService.tr(modelData)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: LauncherSearch.selectedCategory === modelData ? Font.DemiBold : Font.Normal
                        color: LauncherSearch.selectedCategory === modelData ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface
                    }

                }

            }

        }

        LauncherEmojiContent {
            id: emojiContent

            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: LauncherSearch.isEmojiMode
            isSpotlight: root.isSpotlight
            launcherContent: root
            selectedIndex: root.selectedIndex
            onSelectedIndexChanged: {
                if (root.selectedIndex !== selectedIndex)
                    root.selectedIndex = selectedIndex;

            }
            isKeyboardNavigation: root.isKeyboardNavigation
            onIsKeyboardNavigationChanged: {
                if (root.isKeyboardNavigation !== isKeyboardNavigation)
                    root.isKeyboardNavigation = isKeyboardNavigation;

            }
        }

        LauncherWallContent {
            id: wallContent
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: LauncherSearch.isWallMode
            isSpotlight: root.isSpotlight
            launcherContent: root
            selectedIndex: root.selectedIndex
            onSelectedIndexChanged: {
                if (root.selectedIndex !== selectedIndex)
                    root.selectedIndex = selectedIndex;
            }
            isKeyboardNavigation: root.isKeyboardNavigation
            onIsKeyboardNavigationChanged: {
                if (root.isKeyboardNavigation !== isKeyboardNavigation)
                    root.isKeyboardNavigation = isKeyboardNavigation;
            }
        }

        // ── Main Content Container (Grid or List) ──
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !LauncherSearch.isEmojiMode && !LauncherSearch.isWallMode

            GridView {
                id: appGrid

                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                height: parent.height
                visible: !root.hasQuery
                interactive: true
                clip: true
                // hyprphone: a pull past the top drags the drawer (see pullOffset)
                boundsBehavior: PhoneConfig.enabled ? Flickable.DragOverBounds : Flickable.DragAndOvershootBounds
                onDraggingChanged: {
                    if (dragging) root._gridFromTop = contentY <= originY + 1;
                    else if (root._gridFromTop && verticalOvershoot < 0) root.finishPull(-verticalOvershoot * root.pullGain);
                }
                Component.onCompleted: contentItem.transform = [gridPullCounter]
                onVisibleChanged: {
                    if (visible) {
                        contentY = 0;
                        positionViewAtIndex(0, GridView.Beginning);
                    }
                }
                cellWidth: PhoneConfig.enabled
                    ? Math.floor((appGrid.width - 8 * Appearance.effectiveScale) / gridColumns)
                    : 100 * Appearance.effectiveScale
                cellHeight: (PhoneConfig.enabled ? 100 : 110 + 24) * Appearance.effectiveScale
                // Simplified margin calculation to be more robust
                leftMargin: Math.max(0, (width - (gridColumns * cellWidth)) / 2)
                rightMargin: leftMargin
                model: visible ? root.resultsProxy : []

                delegate: Item {
                    width: appGrid.cellWidth
                    height: appGrid.cellHeight

                    AppIcon {
                        anchors.centerIn: parent
                        app: modelData
                        selected: root.selectedIndex === index
                        onHoveredChanged: {
                            if (hovered && GlobalStates.launcherOpen && root.selectedIndex !== index) {
                                root.isKeyboardNavigation = false;
                                root.selectedIndex = index;
                            }
                        }
                    }

                }
                // currentIndex is REMOVED to prevent automatic scrolling artifacts

            }

            Item {
                anchors.fill: parent
                visible: root.hasQuery

                ListView {
                    id: pluginList

                    // hyprphone: a pull past the top drags the drawer (see pullOffset)
                    boundsBehavior: PhoneConfig.enabled ? Flickable.DragOverBounds : Flickable.DragAndOvershootBounds
                    onDraggingChanged: {
                        if (dragging) root._listFromTop = contentY <= originY + 1;
                        else if (root._listFromTop && verticalOvershoot < 0) root.finishPull(-verticalOvershoot * root.pullGain);
                    }
                    Component.onCompleted: contentItem.transform = [listPullCounter]

                    property real _savedY: -1
                    property real _stableY: 0
                    onContentYChanged: {
                        if (LauncherSearch._pendingDeleteRaws.length === 0) _stableY = contentY;
                    }

                    function loadMoreKeepingPosition() {
                        if (pluginList.contentY > 0)
                            pluginList._savedY = pluginList.contentY;

                        LauncherSearch.loadMoreWallpapers();
                        if (pluginList._savedY >= 0) {
                            pluginList.contentY = pluginList._savedY;
                            Qt.callLater(() => {
                                if (pluginList._savedY >= 0) {
                                    pluginList.contentY = pluginList._savedY;
                                    pluginList._savedY = -1;
                                }
                            });
                        }
                    }

                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    width: LauncherSearch.isClipboardMode ? Math.floor(parent.width * 0.4) : parent.width
                    interactive: true
                    clip: true
                    spacing: 4 * Appearance.effectiveScale
                    model: visible ? root.resultsProxy : []
                    currentIndex: root.selectedIndex
                    onCurrentIndexChanged: {
                        if (LauncherSearch._pendingDeleteRaws.length > 0) return;
                        if (visible && currentIndex >= 0) {
                            positionViewAtIndex(currentIndex, ListView.Contain);
                            if (count > 0 && currentIndex >= count - 5)
                                Qt.callLater(() => {
                                return pluginList.loadMoreKeepingPosition();
                            });
                        }
                    }
                    onMovementEnded: {
                        if (contentHeight - contentY - height < 100)
                            Qt.callLater(() => {
                            return pluginList.loadMoreKeepingPosition();
                        });

                    }

                    Behavior on width {
                        enabled: root.opacity === 1 && LauncherSearch.query !== ""

                        NumberAnimation {
                            duration: 300
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                        }

                    }

                    delegate: LauncherListView {
                        result: modelData
                        selected: root.selectedIndex === index
                        onHoveredChanged: {
                            if (hovered) {
                                root.selectedIndex = index;
                                root.isKeyboardNavigation = false;
                            }
                        }
                    }

                }

                ClipboardPreview {
                    id: clipboardPreview

                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: pluginList.right
                    anchors.leftMargin: LauncherSearch.isClipboardMode ? 12 * Appearance.effectiveScale : 0
                    anchors.right: parent.right
                    visible: opacity > 0
                    opacity: LauncherSearch.isClipboardMode ? 1 : 0
                    selectedItem: root.resultsProxy[root.selectedIndex] || null

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutExpo
                        }

                    }

                }

            }

        }

    }

}
