import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

/** A wallpaper in the shape of the phone's screen. */
ColumnLayout {
    id: root
    property string title
    property string source
    property bool locked: false
    signal clicked()

    readonly property real s: Appearance.effectiveScale
    spacing: 8 * s

    Rectangle {
        id: phone
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 132 * root.s
        implicitHeight: Math.round(implicitWidth * Math.min(2.2, PhoneConfig.screenHeight / PhoneConfig.screenWidth))
        radius: Appearance.rounding.button
        color: Appearance.colors.colLayer2
        layer.enabled: true
        layer.effect: OpacityMask { maskSource: Rectangle { width: phone.width; height: phone.height; radius: phone.radius } }

        Image {
            anchors.fill: parent
            source: root.source
            sourceSize.height: 3 * phone.height
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
        }
        StyledText {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 34 * root.s }
            visible: root.locked
            text: DateTime.currentTime
            font.pixelSize: 26 * root.s
            font.family: Appearance.font.family.numbers
            color: "white"
            style: Text.Raised
            styleColor: "#60000000"
        }
        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: tap.pressed ? 0.2 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        MouseArea { id: tap; anchors.fill: parent; onClicked: root.clicked() }
    }
    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: root.title
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }
}
