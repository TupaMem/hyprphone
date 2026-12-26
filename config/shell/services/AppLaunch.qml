pragma Singleton

import QtQuick
import Quickshell

// hyprphone: an app is being started from an icon; panels/Gestures/LaunchSplash grows its
// window out of there.
Singleton {
    // `from`: the icon on the screen, logical px; `launch` starts the app
    signal started(rect from, string icon, var launch)
    // the card hides the drawer now: it goes at once, a slide would be seen over the app
    property bool covering: false
}
