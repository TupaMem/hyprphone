import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../core"
import "../../services"
import ".."

/**
 * A page of Settings: a line about it and its sections below each other. The window writes
 * `title` in its header. What the search found is looked up here by its title (`seek`), so a
 * row or a section needs nothing but its title to be found (services/SearchRegistry.qml).
 */
Flickable {
    id: root
    property string title
    property string note: ""
    property real covered: 0 // from the top, by something of the page's own that does not scroll
    default property alias sections: column.data

    contentHeight: column.implicitHeight + 56 * Appearance.effectiveScale
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: StyledScrollBar {}

    ColumnLayout {
        id: column
        width: root.width - 10 * Appearance.effectiveScale // the scroll bar beside it
        spacing: 12 * Appearance.effectiveScale
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 4 * Appearance.effectiveScale
            Layout.bottomMargin: 12 * Appearance.effectiveScale
            visible: root.note !== ""
            text: root.note
            wrapMode: Text.WordWrap
            color: Appearance.colors.colSubtext
        }
    }

    // ── The search ──
    Connections {
        target: SearchRegistry
        enabled: root.enabled
        function onCurrentSearchChanged() {
            if (SearchRegistry.currentSearch !== "") root.seek(SearchRegistry.currentSearch);
        }
    }
    property Item found: null

    /** Goes to the row or section of that name and lights it up for a moment. */
    function seek(name: string): void {
        const said = I18nService.tr(name);
        let hidden = null;
        const look = item => {
            for (const c of item.children) {
                if (c.title === said) {
                    if (c.visible) return c;
                    hidden = hidden ?? c;
                }
                const deeper = look(c);
                if (deeper) return deeper;
            }
            return null;
        };
        let hit = look(column) ?? hidden;
        if (!hit) return;
        // in a folded section, or a row that only shows with something else switched on
        for (let p = hit; p && p !== column; p = p.parent) if (p.folded === true) p.folded = false;
        while (hit && hit !== column && !(hit.visible && hit.title)) hit = hit.parent;
        if (!hit || hit === column) return;
        root.found = hit;
        settling.restart();
        Qt.callLater(root.aim);
        glow.restart();
    }
    function aim(): void {
        const y = root.found.mapToItem(root.contentItem, 0, 0).y;
        light.y = y;
        glide.to = Math.max(0, Math.min(y - Math.max(root.height * 0.2, root.covered), root.contentHeight - root.height));
        glide.restart();
    }
    // a page just made, or a section just unfolded, takes its places a moment later
    Timer { id: settling; interval: 600 }
    onContentHeightChanged: if (settling.running) Qt.callLater(root.aim)
    NumberAnimation { id: glide; target: root; property: "contentY"; duration: 320; easing.type: Easing.OutCubic }
    onMovementStarted: { settling.stop(); glide.stop(); }

    Rectangle {
        id: light
        parent: root.contentItem
        width: root.found?.width ?? 0
        height: root.found?.height ?? 0
        radius: Appearance.rounding.button
        color: Appearance.colors.colPrimary
        opacity: 0
        visible: opacity > 0
    }
    SequentialAnimation {
        id: glow
        PauseAnimation { duration: 300 }
        NumberAnimation { target: light; property: "opacity"; to: 0.28; duration: 200 }
        PauseAnimation { duration: 500 }
        NumberAnimation { target: light; property: "opacity"; to: 0; duration: 700 }
    }
}
