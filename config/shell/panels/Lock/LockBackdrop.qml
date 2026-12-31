import QtQuick
import QtQuick.Window
import "../../core"
import "../../services"

/** The lock's wallpaper, darkened: white text has to read on any of them. */
Item {
    Image {
        anchors.fill: parent
        source: Wallpapers.getWallpaperPath(Config.options.lock.useSeparateWallpaper && Config.options.lock.wallpaperPath !== "" ? "lockscreen" : "desktop")
        sourceSize: Qt.size(0, Math.round(height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.45) }
            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.25) }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.5) }
        }
    }
}
