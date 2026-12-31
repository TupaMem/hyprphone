pragma Singleton
import QtQuick
import Quickshell
import "../core"

/**
 * The pages of Settings, in the order of the list. Everything that needs to know them asks
 * here: the list, the page loader, the search index and whoever opens a page.
 * `files` are the QML files whose rows and sections the search knows (core/functions/
 * settingsIndex.js reads them). A new page is one entry here. Pages with the same `group`
 * stand together in the list; without one, an entry stands with the entry above it.
 */
Singleton {
    id: root

    /** A list to choose from, over the page: { title, options: [{ value, text, font? }], value, done(value) } */
    property var picking: null

    readonly property string dir: "panels/Settings/pages/"
    readonly property var list: [
        { id: "network", group: "connections", name: I18nService.tr("Network"), canonical: "Network", icon: "wifi", description: I18nService.tr("Wi-Fi, mobile data, hotspot"), component: "Network/NetworkSettings.qml",
          files: ["Network/NetworkMainView.qml", "Network/NetworkMobile.qml"] },
        { id: "bluetooth", name: I18nService.tr("Bluetooth"), canonical: "Bluetooth", icon: "bluetooth", description: I18nService.tr("Devices, pairing"), component: "Bluetooth/BluetoothSettings.qml",
          files: ["Bluetooth/BluetoothMainView.qml"] },

        { id: "audio", group: "device", name: I18nService.tr("Audio"), canonical: "Audio", icon: "volume_up", description: I18nService.tr("Volume, headphones, ringtones, lyrics"), component: "Audio/AudioSettings.qml",
          files: ["Audio/AudioSettings.qml", "Audio/SysSounds.qml", "Audio/MediaSection.qml"] },
        { id: "notifications", name: I18nService.tr("Notifications"), canonical: "Notifications", icon: "notifications", description: I18nService.tr("Shade, quick settings, pop-ups"), component: "Notifications/NotificationSettings.qml",
          files: ["Notifications/NotificationSettings.qml"] },
        { id: "display", name: I18nService.tr("Display"), canonical: "Display", icon: "brightness_6", description: I18nService.tr("Brightness, screen timeout, dark theme, size"), component: "Display/DisplaySettings.qml",
          files: ["Display/DisplaySettings.qml"] },
        { id: "battery", name: I18nService.tr("Battery"), canonical: "Battery", icon: "battery_full", description: I18nService.tr("Charge, saver, health"), component: "Battery/BatterySettings.qml",
          files: ["Battery/BatterySettings.qml"] },

        { id: "customize", group: "looks", name: I18nService.tr("Customize"), canonical: "Customize", icon: "palette", description: I18nService.tr("Wallpaper, colors, fonts"), component: "WallpaperStyle/WallpaperStyleSettings.qml",
          files: ["WallpaperStyle/WallpaperStyleSettings.qml", "WallpaperStyle/ColorSection.qml"] },
        { id: "home", name: I18nService.tr("Home screen"), canonical: "Home screen", icon: "mobile", description: I18nService.tr("Dock, app menu, search"), component: "Home/HomeSettings.qml",
          files: ["Home/HomeSettings.qml", "Home/SearchPrefixes.qml"] },
        { id: "widgets", name: I18nService.tr("Widgets"), canonical: "Widgets", icon: "widgets", description: I18nService.tr("Clock, weather, sound waves"), component: "Widgets/WidgetsSettings.qml",
          files: ["Widgets/WidgetsSettings.qml", "Widgets/ClockSection.qml", "Widgets/GlanceSection.qml", "Widgets/VisualizerSection.qml"] },
        { id: "statusbar", name: I18nService.tr("Status Bar"), canonical: "Status Bar", icon: "toolbar", description: I18nService.tr("What it shows and how it looks"), component: "StatusBar/StatusBarSettings.qml",
          files: ["StatusBar/StatusBarSettings.qml", "StatusBar/ModuleList.qml"] },
        { id: "lock", name: I18nService.tr("Lock screen"), canonical: "Lock screen", icon: "lock", description: I18nService.tr("Automatic lock, notifications"), component: "Lock/LockSettings.qml",
          files: ["Lock/LockSettings.qml"] },
        // from the page above, not in the list
        { id: "lockLook", name: I18nService.tr("Look of the lock screen"), canonical: "Look of the lock screen", icon: "palette", visible: false, component: "Lock/LockLookSettings.qml",
          files: ["Lock/LockLookSettings.qml"] },

        { id: "screenshots", group: "system", name: I18nService.tr("Screenshots"), canonical: "Screenshots", icon: "screenshot", description: I18nService.tr("Saving, folders, screen recording"), component: "Screenshots/ScreenshotSettings.qml",
          files: ["Screenshots/ScreenshotSettings.qml"] },
        { id: "weather", name: I18nService.tr("Weather"), canonical: "Weather", icon: "partly_cloudy_day", description: I18nService.tr("City, units, forecast"), component: "Weather/WeatherSettings.qml",
          files: ["Weather/WeatherSettings.qml"] },
        { id: "system", name: I18nService.tr("System"), canonical: "System", icon: "settings_applications", description: I18nService.tr("Date & time, language, storage"), component: "System/SystemSettings.qml",
          files: ["System/SystemSettings.qml", "System/GameModeSection.qml", "System/DiskSection.qml"] },
        { id: "android", name: I18nService.tr("Android apps"), canonical: "Android apps", icon: "android", visible: EidolonAndroid.present, description: I18nService.tr("Density, language, restart"), component: "Android/AndroidSettings.qml",
          files: ["Android/AndroidSettings.qml"] },
        { id: "about", name: I18nService.tr("About"), canonical: "About", icon: "info", description: I18nService.tr("Shell and system information"), component: "About/AboutSettings.qml",
          files: ["AboutSettings", "AboutMainView", "AboutDependency", "AboutCredits"].map(f => `About/${f}.qml`) },
        // from the picture in the header, not in the list
        { id: "profile", name: I18nService.tr("Profile"), canonical: "Profile", icon: "person", visible: false, component: "Profile/ProfileSettings.qml",
          files: ["Profile/ProfileSettings.qml", "Profile/PresetSection.qml"] }
    ]

    /** The line under a page's name in the list. */
    function about(page: var): string {
        if (page.id === "lock") return Config.options.lock.auto ? I18nService.tr("On, comes when the screen turns off") : I18nService.tr("The lock screen is off");
        return page.description ?? "";
    }

    function indexOf(id: string): int { return root.list.findIndex(p => p.id === id); }

    /** Opens Settings at a page; `search`, a title in English, goes to that row or section. */
    function open(id: string, search: string): void {
        SearchRegistry.pendingJump = { pageIndex: Math.max(0, root.indexOf(id)), query: search };
        GlobalStates.activateSettings();
    }
}
