import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

/**
 * Network Speed Meter widget for the status bar.
 * Refactored for global scaling.
 */
ColumnLayout {
    id: root
    spacing: -2 * Appearance.effectiveScale
    visible: Config.ready && Config.options.bar ? Config.options.bar.show_network_speed : false

    property color color: Appearance.colors.colStatusBarText
    property color subtextColor: Appearance.colors.colStatusBarSubtext

    readonly property string currentUnit: Config.ready && Config.options.bar ? Config.options.bar.network_speed_unit : "KB"

    function formatSpeed(bytes) {
        const k = 1024;
        const mt = 1024 * 1024;
        
        if (root.currentUnit === "MB") {
            return I18nService.amount(bytes / mt, 1, /*tr*/ "MB/s");
        } else if (root.currentUnit === "KB") {
            if (bytes >= mt) return I18nService.amount(bytes / mt, 1, /*tr*/ "MB/s");
            return I18nService.amount(bytes / k, 1, /*tr*/ "KB/s");
        } else {
            if (bytes >= mt) return I18nService.amount(bytes / mt, 1, /*tr*/ "MB/s");
            if (bytes >= k) return I18nService.amount(bytes / k, 1, /*tr*/ "KB/s");
            return I18nService.amount(Math.floor(bytes), 0, /*tr*/ "B/s");
        }
    }

    function isHighSpeed(bytes) {
        const k = 1024;
        const mt = 1024 * 1024;
        if (root.currentUnit === "MB") return bytes >= 0.1 * mt;
        return bytes >= k;
    }

    // TX (Upload) - Top Row
    RowLayout {
        spacing: 2 * Appearance.effectiveScale
        Layout.alignment: Qt.AlignRight
        StyledText {
            text: root.formatSpeed(SystemData.networkTxRate)
            font.family: Appearance.font.family.numbers
            font.pixelSize: Math.round(9 * Appearance.effectiveScale)
            font.weight: Font.Medium
            color: root.color
            horizontalAlignment: Text.AlignRight
        }
        MaterialSymbol {
            text: "arrow_drop_up"
            iconSize: 12 * Appearance.effectiveScale
            color: root.isHighSpeed(SystemData.networkTxRate) ? root.color : root.subtextColor
        }
    }

    // RX (Download) - Bottom Row
    RowLayout {
        spacing: 2 * Appearance.effectiveScale
        Layout.alignment: Qt.AlignRight
        StyledText {
            text: root.formatSpeed(SystemData.networkRxRate)
            font.family: Appearance.font.family.numbers
            font.pixelSize: Math.round(9 * Appearance.effectiveScale)
            font.weight: Font.Medium
            color: root.color
            horizontalAlignment: Text.AlignRight
        }
        MaterialSymbol {
            text: "arrow_drop_down"
            iconSize: 12 * Appearance.effectiveScale
            color: root.isHighSpeed(SystemData.networkRxRate) ? root.color : root.subtextColor
        }
    }
}
