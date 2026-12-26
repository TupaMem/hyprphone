import "../core"
import "../services"
import "../core/functions/NotificationUtils.js" as NotificationUtils
import "../core/functions" as Functions
import QtQuick
import QtQuick.Layouts

import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications

/**
 * A notification that has just come: whose it is, from whom, what. A tap opens the app, a
 * pull down or the arrow unfolds the whole text and the actions (then it waits), a swipe up
 * puts it away into the shade, a swipe to the side for good.
 */
Item {
    id: root
    required property var modelData
    property var notificationObject: modelData
    property bool expanded: false
    property real padding: 14 * Appearance.effectiveScale

    property alias dragDiffX: dragManager.dragDiffX
    property alias dragging: dragManager.dragging
    // which way the finger went first; the card follows only that way
    property string way: ""
    // up it goes with the finger, down it only gives way a little
    property real lift: way !== "y" ? 0 : dragManager.dragDiffY < 0 ? dragManager.dragDiffY : dragManager.dragDiffY * 0.15
    Behavior on lift { enabled: !dragManager.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    readonly property real currentXOffset: background.anchors.leftMargin
    onCurrentXOffsetChanged: MotionLog.note("notification", currentXOffset)

    // hyprphone: flying off. Without it the Behavior below went on holding the card where
    // the finger left it, against the flight, and the card stood there and vanished.
    property bool leaving: false
    function destroyWithAnimation(left = false) {
        root.leaving = true;
        background.anchors.leftMargin = background.anchors.leftMargin; // Break binding
        dragManager.resetDrag();
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }

    SequentialAnimation {
        id: destroyAnimation
        property bool left: true
        running: false
        NumberAnimation {
            target: background.anchors
            property: "leftMargin"
            to: (root.width + 100 * Appearance.effectiveScale) * (destroyAnimation.left ? -1 : 1)
            // hyprphone: on at the finger's speed
            duration: dragManager.flightTime(root.width)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: dragManager.flightCurve(root.width)
        }
        onFinished: {
            if (notificationObject) Notifications.discardNotification(notificationObject.notificationId);
        }
    }

    // up behind the edge, still in the shade
    NumberAnimation {
        id: putAway
        target: root
        property: "lift"
        to: -root.height - 80 * Appearance.effectiveScale
        duration: 180
        easing.type: Easing.OutCubic
        onFinished: if (root.notificationObject) Notifications.timeoutNotification(root.notificationObject.notificationId)
    }
    function tap(at: point): void {
        const arrow = at.x > background.width - 64 * Appearance.effectiveScale && at.y < 48 * Appearance.effectiveScale;
        if (arrow || !root.notificationObject || !Notifications.open(root.notificationObject.notificationId)) root.expanded = !root.expanded;
    }

    implicitHeight: background.height
    width: parent ? parent.width : 400 * Appearance.effectiveScale

    Component.onCompleted: root.updateTimerState()

    onExpandedChanged: {
        root.updateTimerState();
        refreshHoverTimer.restart(); // Kick the system to notice the mouse
    }

    Timer {
        id: refreshHoverTimer
        interval: 150
        onTriggered: root.updateTimerState()
    }

    function updateTimerState() {
        if (!notificationObject || !notificationObject.timer) return;

        // unfolded it is being read
        if (hoverHandler.hovered || dragManager.pressed || root.expanded || root.leaving) {
            notificationObject.timer.stop();
        } else {
            if (!notificationObject.timer.running) {
                notificationObject.timer.start();
            }
        }
    }

    DragManager {
        id: dragManager
        anchors.fill: background
        automaticallyReset: false
        slop: 10 * Appearance.effectiveScale
        onPressedChanged: root.updateTimerState()
        onPressed: root.way = ""
        onMovedChanged: if (moved) root.way = Math.abs(dragDiffX) > Math.abs(dragDiffY) ? "x" : "y"
        onDragDiffYChanged: if (root.way === "y" && dragDiffY > 28 * Appearance.effectiveScale) root.expanded = true
        onTapped: at => root.tap(at)
        onDragReleased: (diffX, diffY) => {
            MotionLog.note("release", 0);
            if (root.way === "y" && diffY < -24 * Appearance.effectiveScale) {
                root.leaving = true;
                root.lift = root.lift; // Break binding
                putAway.start();
            } else if (root.way === "x" && dragManager.flung(diffX, 70 * Appearance.effectiveScale)) {
                root.destroyWithAnimation(diffX < 0);
            } else {
                dragManager.resetDrag();
            }
        }
    }

    StyledRectangularShadow {
        target: background
        transform: Translate { y: root.lift }
        opacity: 1 - (Math.abs(background.anchors.leftMargin) / (root.width * 1.2))
        z: -1
    }

    Rectangle {
        id: background
        anchors.left: parent.left
        width: parent.width
        radius: Appearance.rounding.normal
        color: (notificationObject && notificationObject.isRestartRequired) ? 
            Appearance.colors.colWarningContainer : Appearance.m3colors.m3surfaceContainer
        clip: true
        
        opacity: 1 - (Math.abs(anchors.leftMargin) / (root.width * 1.2))

        transform: Translate { y: root.lift }
        anchors.leftMargin: root.way === "x" ? dragManager.dragDiffX : 0
        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging && !root.leaving
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutQuint
            }
        }

        height: contentColumn.height + root.padding * 2
        Behavior on height {
            NumberAnimation { duration: 200; easing.type: Easing.OutQuint }
        }

        Rectangle { // under the finger
            anchors.fill: parent
            radius: parent.radius
            color: Appearance.m3colors.m3onSurface
            opacity: dragManager.pressed && !dragManager.moved ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: 90 } }
        }

        HoverHandler {
            id: hoverHandler
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onHoveredChanged: root.updateTimerState()
        }

        Column {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.padding
            spacing: 6 * Appearance.effectiveScale

            Item {
                id: texts
                width: parent.width
                height: Math.max(icon.height, lines.height)
                readonly property bool restart: root.notificationObject?.isRestartRequired ?? false
                readonly property color strong: restart ? Appearance.colors.colOnWarningContainer : Appearance.m3colors.m3onSurface
                readonly property color soft: restart ? Appearance.colors.colOnWarningContainer : Appearance.colors.colSubtext

                NotificationAppIcon {
                    id: icon
                    appIcon: Notifications.iconOf(root.notificationObject)
                    appName: root.notificationObject?.appName ?? ""
                    summary: root.notificationObject?.summary ?? ""
                    image: root.notificationObject?.image ?? ""
                    urgency: root.notificationObject?.urgency ?? NotificationUrgency.Normal
                    isRestart: texts.restart
                }
                Column {
                    id: lines
                    anchors { left: icon.right; right: parent.right; leftMargin: 12 * Appearance.effectiveScale }
                    spacing: 1 * Appearance.effectiveScale

                    Item {
                        width: parent.width
                        height: whose.height
                        StyledText {
                            id: whose
                            anchors { left: parent.left; right: arrow.left; rightMargin: 8 * Appearance.effectiveScale }
                            text: texts.restart ? I18nService.tr("Restart Required") : root.notificationObject?.appName || I18nService.tr("Notification")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: texts.soft
                            elide: Text.ElideRight
                        }
                        MaterialSymbol {
                            id: arrow
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: "keyboard_arrow_down"
                            iconSize: 20 * Appearance.effectiveScale
                            color: texts.soft
                            rotation: root.expanded ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutQuint } }
                        }
                    }
                    StyledText {
                        width: parent.width
                        visible: text !== ""
                        text: root.notificationObject?.summary ?? ""
                        font.weight: Font.Medium
                        color: texts.strong
                        wrapMode: root.expanded ? Text.Wrap : Text.NoWrap
                        maximumLineCount: root.expanded ? 3 : 1
                        elide: Text.ElideRight
                    }
                    StyledText {
                        width: parent.width
                        visible: text !== ""
                        text: {
                            const body = NotificationUtils.processNotificationBody(root.notificationObject?.body, root.notificationObject?.appName);
                            return root.expanded ? body.replace(/\n/g, "<br/>") : body.replace(/\n/g, " ");
                        }
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: texts.soft
                        textFormat: Text.StyledText // Better eliding support for simple HTML like <b>
                        wrapMode: root.expanded ? Text.Wrap : Text.NoWrap
                        maximumLineCount: root.expanded ? 12 : 1
                        elide: Text.ElideRight
                    }
                }
            }

            // Actions (Only when expanded) - Flickable Row
            Item {
                width: parent.width
                height: actionsFlickable.height
                visible: root.expanded && notificationObject

                ScrollEdgeFade {
                    target: actionsFlickable
                    vertical: false
                    fadeSize: 32 * Appearance.effectiveScale
                    color: notificationObject && notificationObject.isRestartRequired ? 
                        Appearance.colors.colWarningContainer : Appearance.m3colors.m3surfaceContainer
                }

                StyledFlickable {
                    id: actionsFlickable
                    anchors.fill: parent
                    height: actionsRow.implicitHeight
                    contentWidth: actionsRow.implicitWidth
                    clip: true
                    interactive: true

                    Row {
                        id: actionsRow
                        spacing: 8 * Appearance.effectiveScale
                    
                        readonly property bool isWarning: notificationObject && notificationObject.isRestartRequired
                        readonly property bool hasDefaultAction: {
                            if (!notificationObject) return false;
                            for (var i = 0; i < notificationObject.actions.length; i++) {
                                if (notificationObject.actions[i].identifier === "default") return true;
                            }
                            return false;
                        }
                        readonly property color btnBg: isWarning ? "transparent" : (notificationObject && notificationObject.urgency == NotificationUrgency.Critical ? Appearance.m3colors.m3secondaryContainer : Appearance.m3colors.m3surfaceContainerHighest)
                        readonly property color btnHover: isWarning ? Functions.ColorUtils.applyAlpha("white", 0.05) : (notificationObject && notificationObject.urgency == NotificationUrgency.Critical ? Appearance.m3colors.m3secondaryFixedDim : Appearance.m3colors.m3surfaceBright)

                        readonly property int totalButtons: Math.max(1, visibleChildren.filter(c => c instanceof NotificationActionButton).length)
                        readonly property real buttonWidth: Math.max(100 * Appearance.effectiveScale, (actionsFlickable.width - (spacing * (totalButtons - 1))) / totalButtons)

                        NotificationActionButton {
                            visible: actionsRow.isWarning
                            width: actionsRow.buttonWidth
                            onClicked: {
                                Session.reboot();
                            }
                            colBackground: Appearance.colors.colWarning
                            colBackgroundHover: Functions.ColorUtils.mix(Appearance.colors.colWarning, "white", 0.95)
                            colText: Appearance.colors.colOnWarning
                            contentItem: Item {
                                implicitWidth: innerRowRestart.implicitWidth
                                implicitHeight: innerRowRestart.implicitHeight
                                Row {
                                    id: innerRowRestart
                                    spacing: 4 * Appearance.effectiveScale
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        iconSize: 16 * Appearance.effectiveScale
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Appearance.colors.colOnWarning
                                        text: "restart_alt"
                                    }
                                    StyledText {
                                        text: I18nService.tr("Restart")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: parent.parent.parent.width > 60 * Appearance.effectiveScale
                                        color: Appearance.colors.colOnWarning
                                    }
                                }
                            }
                        }

                        NotificationActionButton {
                            visible: !PhoneConfig.enabled && actionsRow.hasDefaultAction // the tap does it
                            width: actionsRow.buttonWidth
                            onClicked: {
                                if (notificationObject) Notifications.attemptInvokeAction(notificationObject.notificationId, "default");
                            }
                            colBackground: actionsRow.btnBg
                            colBackgroundHover: actionsRow.btnHover
                            colText: actionsRow.isWarning ? Appearance.colors.colOnWarningContainer : 
                                (notificationObject && notificationObject.urgency == NotificationUrgency.Critical) ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3onSurface
                            contentItem: Item {
                                implicitWidth: innerRowView.implicitWidth
                                implicitHeight: innerRowView.implicitHeight
                                Row {
                                    id: innerRowView
                                    spacing: 4 * Appearance.effectiveScale
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        iconSize: 16 * Appearance.effectiveScale
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: parent.parent.parent.colText
                                        text: "visibility"
                                    }
                                    StyledText {
                                        text: I18nService.tr("View")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: parent.parent.parent.width > 60 * Appearance.effectiveScale
                                        color: parent.parent.parent.colText
                                    }
                                }
                            }
                        }

                        NotificationActionButton {
                            visible: !PhoneConfig.enabled // the swipe does it
                            width: actionsRow.buttonWidth
                            buttonText: I18nService.tr("Close")
                            onClicked: {
                                if (notificationObject) Notifications.discardNotification(notificationObject.notificationId);
                            }
                            colBackground: actionsRow.btnBg
                            colBackgroundHover: actionsRow.btnHover
                            colText: actionsRow.isWarning ? Appearance.colors.colOnWarningContainer : 
                                (notificationObject && notificationObject.urgency == NotificationUrgency.Critical) ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3onSurface
                            contentItem: Item {
                                implicitWidth: innerRowClose.implicitWidth
                                implicitHeight: innerRowClose.implicitHeight
                                Row {
                                    id: innerRowClose
                                    spacing: 4 * Appearance.effectiveScale
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        iconSize: 16 * Appearance.effectiveScale
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: parent.parent.parent.colText
                                        text: "close"
                                    }
                                    StyledText {
                                        text: I18nService.tr("Close")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: parent.parent.parent.width > 60 * Appearance.effectiveScale
                                        color: parent.parent.parent.colText
                                    }
                                }
                            }
                        }

                        Repeater {
                            model: notificationObject ? notificationObject.actions : []
                            NotificationActionButton {
                                visible: modelData.identifier !== "default"
                                width: actionsRow.buttonWidth
                                required property var modelData
                                buttonText: modelData.text
                                colBackground: actionsRow.btnBg
                                colBackgroundHover: actionsRow.btnHover
                                colText: actionsRow.isWarning ? Appearance.colors.colOnWarningContainer : 
                                    (notificationObject && notificationObject.urgency == NotificationUrgency.Critical) ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3onSurface
                                onClicked: {
                                    Notifications.attemptInvokeAction(notificationObject.notificationId, modelData.identifier);
                                }
                            }
                        }

                        NotificationActionButton {
                            width: actionsRow.buttonWidth
                            onClicked: {
                                Quickshell.clipboardText = notificationObject.body
                                copyIcon.text = "inventory"
                                copyIconTimer.restart()
                            }
                            colBackground: actionsRow.btnBg
                            colBackgroundHover: actionsRow.btnHover
                            colText: actionsRow.isWarning ? Appearance.colors.colOnWarningContainer : 
                                (notificationObject && notificationObject.urgency == NotificationUrgency.Critical) ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3onSurface

                            Timer {
                                id: copyIconTimer
                                interval: 1500
                                onTriggered: copyIcon.text = "content_copy"
                            }

                            contentItem: Item {
                                implicitWidth: innerRowCopy.implicitWidth
                                implicitHeight: innerRowCopy.implicitHeight
                                Row {
                                    id: innerRowCopy
                                    spacing: 4 * Appearance.effectiveScale
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        id: copyIcon
                                        iconSize: 16 * Appearance.effectiveScale
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: parent.parent.parent.colText
                                        text: "content_copy"
                                    }
                                    StyledText {
                                        text: I18nService.tr("Copy")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: parent.parent.parent.width > 60 * Appearance.effectiveScale
                                        color: parent.parent.parent.colText
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
