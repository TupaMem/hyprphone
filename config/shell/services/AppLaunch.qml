pragma Singleton

import QtQuick
import Quickshell

// hyprphone: an app is being started from an icon; panels/Gestures/LaunchSplash grows its
// window out of there.
Singleton {
    // `from`: the icon on the screen, logical px
    signal started(rect from, string icon)
    // the card hides the drawer now: it goes at once, a slide would be seen over the app
    property bool covering: false
}
