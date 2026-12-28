pragma ComponentBehavior: Bound
import "../../core"
import "../../services"
import "../../widgets"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

/**
 * Where a picture can go (services/Share.qml): a sheet from the bottom. A tap beside it, a
 * swipe down on it or Back puts it away.
 */
PanelWindow {
    id: root

    readonly property real s: Appearance.effectiveScale
    readonly property bool open: GlobalStates.shareOpen

    function choose(run): void {
        GlobalStates.shareOpen = false;
        run();
    }

    visible: open || slide.running
    onOpenChanged: {
        if (open && !slide.running) slide.jump(sheet.height);
        slide.glideTo(open ? 0 : sheet.height);
    }
    // on its way out it lets the next tap through
    mask: open ? null : nothing
    Region { id: nothing }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "hyprphone:share"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Spring { id: slide; to: 0; response: 0.36; damping: 0.9 }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: Math.max(0, 1 - Math.max(0, slide.value) / Math.max(1, sheet.height))
        MouseArea { anchors.fill: parent; onClicked: GlobalStates.shareOpen = false }
    }

    Item {
        anchors.fill: parent
        focus: root.open
        Keys.onEscapePressed: GlobalStates.shareOpen = false
    }

    Rectangle {
        id: sheet
        width: Math.min(parent.width, 560 * root.s)
        anchors.horizontalCenter: parent.horizontalCenter
        height: Math.min(root.height * 0.85, content.implicitHeight + 24 * root.s + below)
        // the swipe home starts there
        readonly property real below: 20 * root.s
        y: parent.height - height + slide.value
        color: Appearance.colors.colLayer0
        topLeftRadius: PhoneConfig.sheetCornerRadius * root.s
        topRightRadius: topLeftRadius

        // when it swings a little past its place there is no gap below it
        Rectangle {
            anchors { top: parent.bottom; left: parent.left; right: parent.right }
            height: 40 * root.s
            color: parent.color
        }

        MouseArea {
            anchors.fill: parent
            property real from: 0
            Speedometer { id: speed }
            onPressed: mouse => {
                from = mapToItem(null, 0, mouse.y).y;
                speed.reset(from);
            }
            onPositionChanged: mouse => {
                const y = mapToItem(null, 0, mouse.y).y;
                speed.add(y);
                slide.jump(Math.max(0, y - from));
            }
            onReleased: done()
            onCanceled: done()
            function done(): void {
                const v = speed.speed();
                slide.release(v);
                if (slide.value + 0.18 * v > 0.35 * sheet.height) GlobalStates.shareOpen = false;
                else slide.glideTo(0);
            }
        }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 16 * root.s; rightMargin: 16 * root.s; topMargin: 10 * root.s }
            height: parent.height - 24 * root.s - sheet.below
            spacing: 12 * root.s

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 36 * root.s
                implicitHeight: 4 * root.s
                radius: height / 2
                color: Appearance.colors.colOnLayer0
                opacity: 0.4
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 14 * root.s
                Image {
                    Layout.preferredHeight: 72 * root.s
                    // as wide as the picture, a very wide one no wider than 120
                    Layout.preferredWidth: implicitHeight > 0 ? Math.min(120 * root.s, 72 * root.s * implicitWidth / implicitHeight) : 0
                    source: Share.path !== "" && root.visible ? Share.url(Share.path) : ""
                    sourceSize.height: 216 * root.s
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                }
                StyledText {
                    Layout.fillWidth: true
                    text: I18nService.tr("Share the screenshot")
                    wrapMode: Text.WordWrap
                    font.pixelSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnLayer0
                }
            }

            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: Math.ceil(count / columns) * cellHeight
                readonly property int columns: 4
                cellWidth: width / columns
                cellHeight: 104 * root.s
                clip: true
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                model: Share.targets

                delegate: RippleButton {
                    id: target
                    required property var modelData
                    width: grid.cellWidth
                    height: grid.cellHeight
                    buttonRadius: Appearance.rounding.normal
                    focusPolicy: Qt.NoFocus
                    colBackground: "transparent"
                    onClicked: root.choose(modelData.run)

                    readonly property string picture: modelData.symbol !== "" ? "" : Quickshell.iconPath(AppSearch.resolve(modelData.icon || "application-x-executable"), true)
                    readonly property string glyph: modelData.symbol !== "" ? modelData.symbol : picture === "" ? "apps" : ""

                    contentItem: Item {
                        Rectangle {
                            id: circle
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 4 * root.s }
                            width: 56 * root.s
                            height: width
                            radius: width / 2
                            color: target.glyph !== "" ? Appearance.colors.colPrimaryContainer : "transparent"
                            MaterialSymbol {
                                anchors.centerIn: parent
                                visible: text !== ""
                                text: target.glyph
                                iconSize: 26 * root.s
                                color: Appearance.colors.colOnPrimaryContainer
                            }
                            Image {
                                anchors.fill: parent
                                anchors.margins: 4 * root.s
                                source: target.picture
                                sourceSize: Qt.size(144, 144)
                            }
                        }
                        StyledText {
                            anchors { top: circle.bottom; topMargin: 6 * root.s; left: parent.left; right: parent.right }
                            horizontalAlignment: Text.AlignHCenter
                            text: target.modelData.name
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer0
                        }
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: !Share.canSend && !Share.looking
                text: I18nService.tr("With KDE Connect or LocalSend installed the picture goes to your other devices from here.")
                wrapMode: Text.WordWrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
                opacity: 0.7
            }

            RippleButton {
                id: lens
                Layout.fillWidth: true
                implicitHeight: lensText.implicitHeight + 24 * root.s
                buttonRadius: Appearance.rounding.normal
                focusPolicy: Qt.NoFocus
                colBackground: Appearance.m3colors.m3surfaceContainerHigh
                onClicked: root.choose(() => {
                    GlobalStates.screenshotGalleryOpen = false;
                    Share.searchByPicture(Share.path);
                })
                contentItem: RowLayout {
                    spacing: 14 * root.s
                    MaterialSymbol { Layout.leftMargin: 16 * root.s; text: "center_focus_strong"; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
                    ColumnLayout {
                        id: lensText
                        Layout.fillWidth: true
                        Layout.rightMargin: 16 * root.s
                        spacing: 1 * root.s
                        StyledText { Layout.fillWidth: true; text: I18nService.tr("Google Lens"); color: Appearance.colors.colOnLayer1 }
                        StyledText {
                            Layout.fillWidth: true
                            text: I18nService.tr("Puts the picture on uguu.se, where anyone with the link can open it")
                            wrapMode: Text.WordWrap
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer1
                            opacity: 0.7
                        }
                    }
                }
            }
        }
    }
}
