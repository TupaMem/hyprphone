import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The colours of the shell: from the wallpaper, one picked by hand, or a ready theme. */
SettingSection {
    id: root
    symbol: "palette"
    title: I18nService.tr("Colors")
    also: ["Theme Color", "Matugen", "Material You", "Accent Color"]

    readonly property var background: Config.options.appearance.background
    property string tab: background.matugen || (background.matugenCustomColor !== "" && background.matugenThemeFile === "") ? "wallpaper" : "basic"
    property bool all: false
    readonly property real s: Appearance.effectiveScale

    Connections {
        target: root.background
        function onWallpaperPathChanged() { MatugenPreviewService.refreshPreviews(); }
    }
    Connections {
        target: WallpaperEngineService
        function onScreenshotVersionChanged() { MatugenPreviewService.refreshPreviews(); }
    }

    ChoiceButtons {
        Layout.fillWidth: true
        Layout.bottomMargin: 8 * root.s
        choices: [{ value: "wallpaper", text: I18nService.tr("Wallpaper color") }, { value: "basic", text: I18nService.tr("Basic colors") }]
        value: root.tab
        onChosen: value => root.tab = value
    }
    Item {
        visible: root.tab === "wallpaper"
        Layout.fillWidth: true
        implicitHeight: schemes.implicitHeight
        GridLayout {
            id: schemes
            width: parent.width
            columns: 5
            rowSpacing: 4 * root.s
            columnSpacing: 4 * root.s
            opacity: MatugenPreviewService.loading ? 0.3 : 1
            enabled: !MatugenPreviewService.loading
            Repeater {
                model: MatugenPreviewService.matugenSchemes
                ColorCard {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    label: I18nService.tr(modelData.name)
                    cardColors: MatugenPreviewService.previews["desktop_" + modelData.id] ?? Array(3).fill(Appearance.m3colors.m3surfaceContainerHigh)
                    isSelected: root.background.matugen && root.background.matugenScheme === modelData.id
                    onClicked: {
                        root.background.matugen = true;
                        root.background.matugenCustomColor = "";
                        root.background.matugenThemeFile = "";
                        Wallpapers.applyScheme(modelData.id);
                    }
                }
            }
            ColorCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: I18nService.tr("Accent Picker")
                iconName: "colorize"
                cardColors: [Appearance.m3colors.m3primary, Appearance.m3colors.m3secondary, Appearance.m3colors.m3tertiary]
                isSelected: !root.background.matugen && root.background.matugenCustomColor !== "" && root.background.matugenThemeFile === ""
                onClicked: {
                    GlobalStates.accentPickerTarget = "desktop";
                    GlobalStates.accentPickerOpen = true;
                }
            }
        }
        MaterialLoadingIndicator {
            anchors.centerIn: parent
            visible: MatugenPreviewService.loading
            loading: visible
            implicitSize: 60 * root.s
        }
    }
    GridLayout {
        visible: root.tab === "basic"
        Layout.fillWidth: true
        columns: 5
        rowSpacing: 4 * root.s
        columnSpacing: 4 * root.s
        Repeater {
            model: {
                const colors = MatugenPreviewService.basicColors, first = colors.slice(0, 10);
                const chosen = colors.findIndex(c => c.file === root.background.matugenThemeFile);
                return root.all ? colors : chosen >= 10 ? colors.slice(0, 9).concat([colors[chosen]]) : first;
            }
            ColorCard {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                label: modelData.name
                cardColors: modelData.colors
                isSelected: !root.background.matugen && root.background.matugenThemeFile === modelData.file
                onClicked: {
                    root.background.matugen = false;
                    root.background.matugenScheme = "";
                    root.background.matugenSource = "";
                    Wallpapers.applyTheme(modelData.file);
                }
            }
        }
    }
    SettingRow {
        visible: root.tab === "basic" && MatugenPreviewService.basicColors.length > 10
        Layout.topMargin: 8 * root.s
        symbol: root.all ? "expand_less" : "expand_more"
        title: root.all ? I18nService.tr("Show less") : I18nService.tr("Show more colors")
        onTapped: root.all = !root.all
    }
}
