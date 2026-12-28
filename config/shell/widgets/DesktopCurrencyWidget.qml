import "../core"
import "../services"
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import "."

Item {
    id: root
    
    property var cfg: Config.ready ? Config.options.appearance.currencyWidget : null
    property string sizeMode: cfg ? cfg.sizeMode : "2x1"

    readonly property real baseWidth: 132 * Appearance.effectiveScale
    readonly property real baseHeight: 108 * Appearance.effectiveScale
    readonly property real gap: 12 * Appearance.effectiveScale

    readonly property real width1x1: baseWidth
    readonly property real width2x1: (baseWidth * 2) + gap

    implicitHeight: baseHeight
    implicitWidth: {
        if (sizeMode === "1x1") return width1x1;
        return width2x1;
    }

    Behavior on implicitWidth {
        NumberAnimation {
            duration: 250
            easing.bezierCurve: [0.2, 0, 0, 1]
        }
    }

    // Main Card Rectangle (Colored using colPrimaryContainer)
    Rectangle {
        id: card
        anchors.fill: parent
        radius: 30 * Appearance.effectiveScale
        color: Appearance.colors.colPrimaryContainer

        // Mask content inside parent corners
        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: card.width
                height: card.height
                radius: card.radius
            }
        }

        Item {
            anchors.fill: parent

            // ── [RADICAL M3 DESAIN 1x1: Original end4-pC Layout (Top-Right Icon, Left Bottom-Aligned Texts)] ──
            Item {
                visible: sizeMode === "1x1"
                anchors.fill: parent

                // Sisi Atas Kiri: Info teks mata uang dasar (e.g. "to IDR")
                ColumnLayout {
                    spacing: 0
                    anchors {
                        top: parent.top
                        left: parent.left
                        topMargin: 14 * Appearance.effectiveScale
                        leftMargin: 14 * Appearance.effectiveScale
                    }
                    StyledText {
                        text: CurrencyService.errorMessage || I18nService.tr("Rates")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnPrimaryContainer
                        opacity: 0.6
                    }
                    StyledText {
                        text: I18nService.tr("to %1").replace("%1", CurrencyService.baseCurrency)
                        font.pixelSize: 10 * Appearance.effectiveScale
                        font.weight: Font.Bold
                        color: Appearance.colors.colPrimary
                    }
                }

                // Sisi Atas Kanan: Material Shape Wrapped Symbol (Top Right)
                MaterialShape {
                    id: currencyIconShape
                    width: 34 * Appearance.effectiveScale
                    height: 34 * Appearance.effectiveScale
                    shape: MaterialShape.Shape.Bun
                    color: Appearance.colors.colPrimary
                    anchors {
                        top: parent.top
                        right: parent.right
                        topMargin: 14 * Appearance.effectiveScale
                        rightMargin: 14 * Appearance.effectiveScale
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "payments"
                        iconSize: 18 * Appearance.effectiveScale
                        color: Appearance.colors.colOnPrimary
                    }
                }

                // Sisi Bawah Kiri: 2 Stacked Rates (Bottom-Aligned Left)
                ColumnLayout {
                    spacing: -2 * Appearance.effectiveScale
                    anchors {
                        bottom: parent.bottom
                        left: parent.left
                        right: parent.right
                        bottomMargin: 14 * Appearance.effectiveScale
                        leftMargin: 14 * Appearance.effectiveScale
                        rightMargin: 14 * Appearance.effectiveScale
                    }
                    
                    // Quote 1 Row (USD)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4 * Appearance.effectiveScale

                        StyledText {
                            text: CurrencyService.quote1
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimaryContainer
                            opacity: 0.6
                        }
                        
                        Item { Layout.fillWidth: true } // Spacer

                        StyledText {
                            text: {
                                let v = CurrencyService.rates[CurrencyService.quote1] || 0.0;
                                if (v > 0.0) return I18nService.number(Math.round(v), 0);
                                return CurrencyService.errorMessage || "...";
                            }
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.family: Appearance.font.family.numbers
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                    }

                    // Quote 2 Row (EUR)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4 * Appearance.effectiveScale

                        StyledText {
                            text: CurrencyService.quote2
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimaryContainer
                            opacity: 0.6
                        }
                        
                        Item { Layout.fillWidth: true } // Spacer

                        StyledText {
                            text: {
                                let v = CurrencyService.rates[CurrencyService.quote2] || 0.0;
                                if (v > 0.0) return I18nService.number(Math.round(v), 0);
                                return CurrencyService.errorMessage || "...";
                            }
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.family: Appearance.font.family.numbers
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                    }
                }
            }

            // ── [RADICAL M3 DESAIN 2x1: Wavy Sparkline / Trading Card] ──
            Item {
                visible: sizeMode === "2x1"
                anchors.fill: parent

                // Wavy line di background untuk kesan trading chart live yang sangat premium
                Canvas {
                    id: sparklineCanvas
                    anchors.fill: parent
                    opacity: 0.35
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);

                        // Draw a smooth sparkline trend
                        ctx.strokeStyle = Appearance.colors.colOnPrimaryContainer;
                        ctx.lineWidth = 2 * Appearance.effectiveScale;
                        ctx.lineCap = "round";
                        ctx.beginPath();
                        
                        let points = [0.8, 0.6, 0.75, 0.4, 0.55, 0.3, 0.45, 0.2];
                        let step = width / (points.length - 1);
                        
                        ctx.moveTo(0, height * points[0]);
                        for (let i = 1; i < points.length; i++) {
                            let x = i * step;
                            let y = height * points[i];
                            // Curving coordinates
                            let prevX = (i - 1) * step;
                            let prevY = height * points[i - 1];
                            ctx.bezierCurveTo(prevX + step/2, prevY, x - step/2, y, x, y);
                        }
                        ctx.stroke();
                    }
                }

                // Sisi Kiri: Base currency label besar
                ColumnLayout {
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin: 20 * Appearance.effectiveScale
                    }
                    spacing: -4 * Appearance.effectiveScale

                    StyledText {
                        text: CurrencyService.errorMessage || I18nService.tr("Rates")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimaryContainer
                        opacity: 0.8
                    }

                    StyledText {
                        text: CurrencyService.baseCurrency
                        font.pixelSize: Math.round(42 * Appearance.effectiveScale)
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimaryContainer
                    }
                }

                // Area Kanan: Split Solid Panel dengan sudut KIRI membulat (Rounded Left Edge)
                Rectangle {
                    id: rightSplitPanel
                    width: 140 * Appearance.effectiveScale
                    radius: 30 * Appearance.effectiveScale
                    color: Appearance.colors.colPrimary
                    
                    anchors {
                        right: parent.right
                        top: parent.top
                        bottom: parent.bottom
                    }

                    // Grid data mata uang di dalam panel kanan (tanpa pemotongan k)
                    GridLayout {
                        anchors.fill: parent
                        anchors.margins: 14 * Appearance.effectiveScale
                        columns: 2
                        rowSpacing: 4 * Appearance.effectiveScale
                        columnSpacing: 10 * Appearance.effectiveScale

                        Repeater {
                            model: 4
                            delegate: ColumnLayout {
                                spacing: -4 * Appearance.effectiveScale

                                property string quoteCurrency: {
                                    if (index === 0) return CurrencyService.quote1;
                                    if (index === 1) return CurrencyService.quote2;
                                    if (index === 2) return CurrencyService.quote3;
                                    return CurrencyService.quote4;
                                }

                                property real rateVal: {
                                    let r = CurrencyService.rates[quoteCurrency];
                                    return r !== undefined ? r : 0.0;
                                }

                                StyledText {
                                    text: quoteCurrency
                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                    font.weight: Font.Bold
                                    color: Appearance.colors.colOnPrimary
                                }

                                StyledText {
                                    text: {
                                        // what went wrong stands on the left, once and in full
                                        if (CurrencyService.loading || rateVal === 0.0) return "…";
                                        return I18nService.number(rateVal, rateVal < 1000 ? 2 : 0);
                                    }
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: Font.Bold
                                    color: Appearance.colors.colOnPrimary
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
