pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../core/functions/timeWords.js" as TimeWords
import "../../services"
import "../../widgets"
import "../../widgets/clock"

/**
 * The clock of the lock screen, in the face and look chosen in Settings. It changes once a
 * minute and never by itself in between: no seconds, no animation.
 */
Item {
    id: root

    readonly property var look: Config.options.lock.clock
    property string face: look.face
    property real size: look.size / 100
    // as wide and as high as it may get; a bigger face is made smaller
    property real room: Infinity
    property real roomY: Infinity

    readonly property real s: Appearance.effectiveScale * size
    readonly property color tint: LockLook.tint(look.color)
    readonly property int weight: look.weight === "light" ? Font.Light : look.weight === "bold" ? Font.Black : Font.Medium
    readonly property bool atLeft: look.side === "left"

    readonly property bool day24: Config.options.time.timeStyle === "24H"
    readonly property int hour: day24 ? DateTime.hours : DateTime.hours % 12 || 12
    readonly property string hh: String(hour).padStart(2, "0")
    readonly property string mm: String(DateTime.minutes).padStart(2, "0")

    readonly property real fit: Math.min(1, room / Math.max(1, loader.implicitWidth), roomY / Math.max(1, loader.implicitHeight))
    implicitWidth: loader.implicitWidth * fit
    implicitHeight: loader.implicitHeight * fit

    Loader {
        id: loader
        scale: root.fit
        transformOrigin: Item.TopLeft
        sourceComponent: ({ tall: tall, cards: cards, pixel: pixel, analog: analog, words: words })[root.face] ?? line
    }

    component Digits: StyledText {
        font.family: Appearance.font.family.lockscreenTimeFont
        font.weight: root.weight
        color: root.tint
    }

    Component {
        id: line
        Digits {
            text: DateTime.currentTime
            font.pixelSize: 104 * root.s
        }
    }

    Component {
        id: tall
        Column {
            // digits have room above and below them that two lines do not need between them
            spacing: -0.34 * 156 * root.s
            topPadding: -0.12 * 156 * root.s
            bottomPadding: -0.2 * 156 * root.s
            Digits { text: root.hh; font.pixelSize: 156 * root.s }
            Digits { text: root.mm; font.pixelSize: 156 * root.s }
        }
    }

    Component {
        id: cards
        Row {
            spacing: 10 * root.s
            Repeater {
                model: [root.hh, root.mm]
                Rectangle {
                    id: card
                    required property string modelData
                    width: 136 * root.s
                    height: 144 * root.s
                    radius: 34 * root.s
                    color: Qt.rgba(0, 0, 0, 0.42)
                    Digits { anchors.centerIn: parent; text: card.modelData; font.pixelSize: 92 * root.s }
                }
            }
        }
    }

    Component {
        id: pixel
        PixelClock {
            cfg: ({ isVertical: true, size: 100 * root.size })
            hour: root.hour
            tintBold: root.tint
            tintSoft: LockLook.shade(root.look.color)
        }
    }

    Component {
        id: analog
        Item {
            id: dial
            readonly property real r: 116 * root.s
            implicitWidth: 2 * r
            implicitHeight: 2 * r
            MaterialShape {
                visible: root.look.shape !== "None"
                implicitSize: 2 * dial.r
                shapeString: visible ? root.look.shape : "Circle"
                color: Qt.rgba(0, 0, 0, 0.42)
            }
            component Hand: Item {
                id: hand
                property real turn
                property real from: 0
                property real to
                property real thick
                property color color: root.tint
                anchors.fill: parent
                rotation: turn * 360
                Rectangle {
                    x: (hand.width - width) / 2
                    y: hand.height / 2 - hand.to * dial.r
                    width: hand.thick * root.s
                    height: (hand.to - hand.from) * dial.r + (hand.from > 0 ? 0 : width / 2)
                    radius: width / 2
                    color: hand.color
                    antialiasing: true
                }
            }
            Repeater {
                model: 12
                Hand {
                    required property int index
                    turn: index / 12
                    from: index % 3 === 0 ? 0.72 : 0.77
                    to: 0.82
                    thick: index % 3 === 0 ? 5 : 3
                    color: Qt.rgba(1, 1, 1, 0.7)
                }
            }
            Hand { turn: (DateTime.hours % 12 + DateTime.minutes / 60) / 12; to: 0.46; thick: 14 }
            Hand { turn: DateTime.minutes / 60; to: 0.68; thick: 7; color: "white" }
        }
    }

    Component {
        id: words
        Column {
            id: spoken
            readonly property var said: TimeWords.say(root.hour, DateTime.minutes, I18nService.languageCode)
            spacing: -10 * root.s
            Repeater {
                model: spoken.said.hours.concat(spoken.said.minutes)
                Digits {
                    required property string modelData
                    required property int index
                    readonly property bool hours: index < spoken.said.hours.length
                    x: root.atLeft ? 0 : (parent.width - width) / 2
                    text: modelData
                    font.pixelSize: 56 * root.s
                    font.weight: hours ? Math.max(root.weight, Font.DemiBold) : Math.min(root.weight, Font.Normal)
                    color: hours ? root.tint : "white"
                }
            }
        }
    }
}
