import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 2 * Appearance.effectiveScale

    SearchHandler {
        searchString: "Wallpaper Transition"
        aliases: ["Transition", "Wallpaper Animation", "Animation", "Shader"]
    }

    property var transitionOptions: [
        { name: /*tr*/ "Random", value: "random", icon: "shuffle" },
        { name: /*tr*/ "None", value: "", icon: "block" },
        { name: /*tr*/ "Material Shape", value: "materialshape", icon: "category" },
        { name: /*tr*/ "Circle", value: "circleSelect", icon: "circle" },
        { name: /*tr*/ "Circle Pit", value: "circlePit", icon: "blur_circular" },
        { name: /*tr*/ "Magic", value: "magic", icon: "auto_awesome" },
        { name: /*tr*/ "Doom", value: "Doom", icon: "whatshot" },
        { name: /*tr*/ "Peel", value: "Peel", icon: "layers" },
        { name: /*tr*/ "Fade", value: "transition", icon: "gradient" },
        { name: /*tr*/ "Pixelate", value: "pixelate", icon: "grain" },
        { name: /*tr*/ "Stripes", value: "stripes", icon: "texture_minus" },
        { name: /*tr*/ "CRT", value: "crt", icon: "tv" },
        { name: /*tr*/ "Dissolve", value: "dissolve", icon: "blur_on" },
        { name: /*tr*/ "Glitch", value: "glitch", icon: "bug_report" },
        { name: /*tr*/ "Ripple", value: "ripple", icon: "water" },
        { name: /*tr*/ "Shatter", value: "shatter", icon: "broken_image" }
    ]

    function displayForValue(v) {
        if (v === undefined) v = "random";
        for (let i = 0; i < root.transitionOptions.length; i++) {
            if (root.transitionOptions[i].value === v) return I18nService.tr(root.transitionOptions[i].name);
        }
        return I18nService.tr("Random");
    }

    SegmentedWrapper {
        id: transitionCard
        Layout.fillWidth: true
        implicitHeight: Math.max(64 * Appearance.effectiveScale, transitionRow.implicitHeight)
        orientation: Qt.Vertical
        color: Appearance.m3colors.m3surfaceContainerHigh

        RippleButton {
            id: transitionClickArea
            anchors.fill: parent
            colBackground: Appearance.m3colors.m3surfaceContainerHigh
            colBackgroundHover: Appearance.m3colors.m3surfaceContainerHigh
            buttonRadius: 0
            topLeftRadius: transitionCard.rTopLeft
            topRightRadius: transitionCard.rTopRight
            bottomLeftRadius: transitionCard.rBottomLeft
            bottomRightRadius: transitionCard.rBottomRight

            property real comboClosedAt: 0

            onClicked: {
                if (Date.now() - comboClosedAt < 250) return;
                transitionCombo.isOpened = !transitionCombo.isOpened;
            }

            Connections {
                target: transitionCombo
                function onIsOpenedChanged() {
                    if (!transitionCombo.isOpened) transitionClickArea.comboClosedAt = Date.now();
                }
            }
        }

        RowLayout {
            id: transitionRow
            anchors.fill: parent
            anchors {
                leftMargin: 16 * Appearance.effectiveScale
                rightMargin: 16 * Appearance.effectiveScale
            }
            spacing: 16 * Appearance.effectiveScale

            MaterialSymbol {
                text: "animation"
                iconSize: 24 * Appearance.effectiveScale
                color: Appearance.colors.colPrimary
            }
            StyledText {
                text: I18nService.tr("Wallpaper transition")
                color: Appearance.colors.colOnLayer1
                Layout.fillWidth: true
            }

            StyledComboBox {
                id: transitionCombo
                Layout.preferredWidth: 160 * Appearance.effectiveScale
                bgRadius: height / 2
                model: root.transitionOptions.map(o => I18nService.tr(o.name))
                text: Config.ready ? root.displayForValue(Config.options.appearance.background.wallpaperTransition) : I18nService.tr("Random")
                onAccepted: (val) => {
                    if (!Config.ready) return;
                    for (let i = 0; i < root.transitionOptions.length; i++) {
                        if (I18nService.tr(root.transitionOptions[i].name) === val) {
                            Config.options.appearance.background.wallpaperTransition = root.transitionOptions[i].value;
                            break;
                        }
                    }
                }
            }
        }
    }
}
