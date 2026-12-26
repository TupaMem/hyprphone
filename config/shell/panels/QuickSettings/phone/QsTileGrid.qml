import QtQuick
import Quickshell
import "../../../core"
import "../../../services"
import "../../../core/functions/quickToggles.js" as Tiles

/**
 * Tiles in rows of `columns`, each at a computed place, so that they slide when the list
 * changes. In edit mode a tile is dragged onto another one to take its place.
 */
Item {
    id: root

    // [{ type, size }]
    property var list: []
    property int columns: Tiles.COLUMNS
    property bool editMode: false
    property bool listed: true
    // 0 only the first `foldedRows` rows, 1 the whole list; between them the tiles that are
    // in both slide to their place and the others come in
    property real unfold: 1
    property int foldedRows: 2
    property real tileHeight: 64 * s
    property real gap: 8 * s

    signal openPage(string page)
    signal closeThen(var action)

    readonly property real s: Appearance.effectiveScale
    readonly property real captionHeight: 22 * s
    // set directly for tiles that are not in the list
    property var cells: Tiles.pack(list, columns)
    readonly property real cellWidth: (width - gap * (columns - 1)) / columns

    // the player across the whole width has a second line of controls while it has a track
    function heightOf(cell) {
        return cell.type === "media" && cell.size === 4 && MprisController.activePlayer ? 124 * s : tileHeight;
    }
    // a row of wide tiles has no captions and needs no room for them
    readonly property var rowTops: topsOf(cells)
    function topsOf(cells) {
        const tops = [];
        let y = 0;
        for (let row = 0; row < Tiles.rowCount(cells); row++) {
            tops.push(y);
            const inRow = cells.filter(c => c.row === row);
            y += Math.max(...inRow.map(heightOf)) + gap + (inRow.some(c => c.size === 1) ? captionHeight : 0);
        }
        tops.push(y);
        return tops;
    }
    readonly property var foldedCells: Tiles.folded(list, columns, foldedRows)
    readonly property var foldedTops: topsOf(foldedCells)
    readonly property real fullHeight: Math.max(0, rowTops[rowTops.length - 1] - gap)
    readonly property real foldedHeight: Math.max(0, foldedTops[foldedTops.length - 1] - gap)
    implicitHeight: unfold < 1 ? foldedHeight + (fullHeight - foldedHeight) * unfold : fullHeight

    property string dragged: ""
    property string target: ""

    function typeAt(x, y) {
        let row = 0;
        while (row < rowTops.length - 2 && y >= rowTops[row + 1]) row++;
        const column = Math.max(0, Math.min(columns - 1, Math.floor(x / (cellWidth + gap))));
        const index = Tiles.indexAt(cells, row, column);
        return cells[index]?.type ?? "";
    }

    Repeater {
        model: ScriptModel { values: root.cells.map(c => c.type) }

        QsTile {
            id: tile
            required property string modelData
            readonly property var cell: root.cells.find(c => c.type === modelData) ?? null
            readonly property var foldedCell: root.foldedCells.find(c => c.type === modelData) ?? null
            readonly property real column: !cell ? 0 : foldedCell ? foldedCell.column + (cell.column - foldedCell.column) * root.unfold : cell.column
            readonly property real homeX: column * (root.cellWidth + root.gap)
            readonly property real homeY: !cell ? 0 : foldedCell
                ? root.foldedTops[foldedCell.row] + (root.rowTops[cell.row] - root.foldedTops[foldedCell.row]) * root.unfold
                : root.rowTops[cell.row]
            opacity: foldedCell ? 1 : root.unfold
            visible: opacity > 0
            property real dx: 0
            property real dy: 0
            readonly property bool moving: root.dragged === modelData

            type: modelData
            size: cell?.size ?? 1
            editMode: root.editMode
            listed: root.listed
            dropTarget: root.target === modelData && !moving
            bodyHeight: cell ? root.heightOf(cell) : root.tileHeight
            x: homeX + dx
            y: homeY + dy
            z: moving ? 2 : 0
            width: root.cellWidth * size + root.gap * (size - 1)
            height: bodyHeight + (caption ? root.captionHeight : 0)

            Behavior on x { enabled: !tile.moving && root.editMode; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !tile.moving && root.editMode; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on width { enabled: root.editMode; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            onOpenPage: page => root.openPage(page)
            onCloseThen: action => root.closeThen(action)
            onDragMoved: (x, y) => {
                root.dragged = modelData;
                dx = x; dy = y;
                root.target = root.typeAt(tile.x + tile.width / 2, tile.y + tile.bodyHeight / 2);
            }
            onDropped: {
                const target = root.target;
                root.dragged = ""; root.target = "";
                dx = 0; dy = 0;
                if (target !== "" && target !== modelData) QuickToggles.moveTo(modelData, target);
            }
        }
    }
}
