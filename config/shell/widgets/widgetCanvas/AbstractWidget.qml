import QtQuick

/** Something a finger or a mouse drags around: the floating lyrics. */
MouseArea {
    id: root
    property bool animateXPos: !root.dragging && root.isLoaded
    property bool animateYPos: !root.dragging && root.isLoaded
    property bool draggable: true
    readonly property bool dragging: drag.active

    signal dragFinished(real newX, real newY)

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    drag.target: draggable ? dragProxy : undefined
    cursorShape: (draggable && containsPress) ? Qt.ClosedHandCursor : draggable ? Qt.SizeAllCursor : Qt.ArrowCursor

    Item {
        id: dragProxy
        parent: root.parent
        x: root.x
        y: root.y
    }

    Binding {
        target: root
        property: "x"
        value: dragProxy.x
        when: root.dragging
        restoreMode: Binding.RestoreNone
    }
    Binding {
        target: root
        property: "y"
        value: dragProxy.y
        when: root.dragging
        restoreMode: Binding.RestoreNone
    }

    onDraggingChanged: {
        dragProxy.x = root.x
        dragProxy.y = root.y
        if (!dragging) root.dragFinished(root.x, root.y)
    }

    property bool isLoaded: false
    Timer {
        interval: 500
        running: true
        onTriggered: root.isLoaded = true
    }

    Behavior on x {
        enabled: animateXPos
        NumberAnimation { duration: 300; easing.type: Easing.OutExpo }
    }
    Behavior on y {
        enabled: animateYPos
        NumberAnimation { duration: 300; easing.type: Easing.OutExpo }
    }
}
