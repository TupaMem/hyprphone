import QtQuick
import "../services"

/**
 * Lightweight search handler for deep-linking.
 * Supports aliases for better search coverage.
 */
Item {
    id: root
    visible: false
    
    // The canonical string this handler responds to
    property string searchString: ""
    
    // Additional keywords that should trigger this handler
    property var aliases: []
    
    // The Flickable that should be scrolled (optional, finds parent by default)
    property var flickable: null
    
    // The item to highlight (defaults to parent)
    property var targetItem: parent

    function findFlickable(item) {
        if (!item) return null;
        if (item.hasOwnProperty("contentY") && item.hasOwnProperty("contentHeight")) return item;
        return findFlickable(item.parent);
    }

    Connections {
        target: SearchRegistry
        function onCurrentSearchChanged() {
            const query = SearchRegistry.currentSearch.toLowerCase();
            if (query === "" || root.searchString === "") return;
            
            // Match canonical name OR any alias (with substring support)
            const isCanonicalMatch = root.searchString.toLowerCase().includes(query);
            let isAliasMatch = false;
            if (root.aliases) {
                for (let i = 0; i < root.aliases.length; i++) {
                    if (root.aliases[i].toLowerCase().includes(query)) {
                        isAliasMatch = true;
                        break;
                    }
                }
            }

            if (isCanonicalMatch || isAliasMatch) {
                // console.log("[SearchHandler] Triggered for:", root.searchString);
                
                Qt.callLater(() => {
                    root.found = root.flickable || findFlickable(root.parent);
                    if (!root.found) return;
                    root.aim();
                    settling.restart();
                    highlightAnim.restart();
                });
            } else settling.stop();
        }
    }

    // Sections above may load only now (LazySection) and push the target away: stay on it
    // until they have, or until the finger takes the page.
    property Flickable found: null
    function aim(): void {
        if (!root.found) return;
        const pos = root.targetItem.mapToItem(root.found.contentItem, 0, 0);
        root.found.contentY = Math.max(0, Math.min(pos.y - 40, root.found.contentHeight - root.found.height));
    }
    Timer { id: settling; interval: 1500 }
    Connections {
        target: settling.running ? root.found : null
        function onContentHeightChanged() { settling.restart(); Qt.callLater(root.aim); }
        function onMovementStarted() { settling.stop(); }
    }

    SequentialAnimation {
        id: highlightAnim
        NumberAnimation { target: root.targetItem; property: "opacity"; from: 1; to: 0.3; duration: 200 }
        NumberAnimation { target: root.targetItem; property: "opacity"; from: 0.3; to: 1; duration: 400 }
    }
}
