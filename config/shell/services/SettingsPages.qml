pragma Singleton
import QtQuick
import Quickshell
import "../core"

/**
 * The pages of Settings, in the order of the list. Everything that needs to know them asks
 * here: the list, the page loader, the search index and whoever opens a page.
 * `files` are the QML files whose texts the search looks through.
 */
Singleton {
    id: root

    // a page was asked for, also when it is the one already chosen
    signal opened(int index)

    readonly property string dir: "panels/Settings/pages/"
    readonly property var list: [
        { id: "network", name: I18nService.tr("Network"), canonical: "Network", icon: "wifi", description: I18nService.tr("Wi-Fi, mobile data, hotspot"), component: "Network/NetworkSettings.qml",
          files: ["Network/NetworkSettings.qml", "Network/NetworkMainView.qml", "Network/NetworkMobile.qml", "Network/NetworkSavedView.qml"] },
        { id: "bluetooth", name: I18nService.tr("Bluetooth"), canonical: "Bluetooth", icon: "bluetooth", description: I18nService.tr("Devices, pairing"), component: "Bluetooth/BluetoothSettings.qml",
          files: ["Bluetooth/BluetoothSettings.qml"] },
        { id: "audio", name: I18nService.tr("Audio"), canonical: "Audio", icon: "volume_up", description: I18nService.tr("Output, input, system sounds"), component: "Audio/AudioSettings.qml",
          files: ["Audio/AudioSettings.qml", "Audio/SysSounds.qml"] },
        { id: "display", name: I18nService.tr("Display"), canonical: "Display", icon: "brightness_6", description: I18nService.tr("Brightness, screen timeout, night light, size"), component: "Display/DisplaySettings.qml",
          files: ["Display/DisplaySettings.qml", "Display/DisplayEyeCare.qml"] },
        { id: "battery", name: I18nService.tr("Battery"), canonical: "Battery", icon: "battery_full", description: I18nService.tr("Charge, saver, health"), component: "Battery/BatterySettings.qml",
          files: ["Battery/BatterySettings.qml"] },
        { id: "lock", name: I18nService.tr("Lock screen"), canonical: "Lock screen", icon: "lock", description: I18nService.tr("Automatic lock, notifications"), component: "Lock/LockSettings.qml",
          files: ["Lock/LockSettings.qml"] },
        { id: "customize", name: I18nService.tr("Customize"), canonical: "Customize", icon: "palette", description: I18nService.tr("Wallpaper, colors, status bar"), component: "WallpaperStyle/WallpaperStyleSettings.qml",
          files: ["WsWallpaperCycle", "WsWallpaperTransition", "WallpaperStyleSettings", "WsThemeColor", "WsLauncher", "WsDock", "WsOverview", "WsCava", "WsOverlay", "WsStatusBar", "WsScreenDecor", "WsTypography"].map(f => `WallpaperStyle/${f}.qml`) },
        { id: "widgets", name: I18nService.tr("Widgets"), canonical: "Widgets", icon: "widgets", description: I18nService.tr("Desktop widgets"), component: "Widgets/WidgetsSettings.qml",
          files: ["Widgets/WidgetsSettings.qml", "WallpaperStyle/WsClock.qml", "Widgets/WsAtAGlance.qml", "Widgets/WsDesktopMedia.qml", "Widgets/WsSystemMonitor.qml", "Widgets/WsWeather.qml", "Widgets/WsCurrency.qml", "Widgets/WsGithub.qml"] },
        { id: "system", name: I18nService.tr("System"), canonical: "System", icon: "settings_applications", description: I18nService.tr("Date & time, language, storage"), component: "System/SystemSettings.qml",
          files: ["SystemSettings", "SysDateTime", "SysLanguage", "SysScreenshot", "SysPerformance", "SysGameMode", "SysDisk", "SysSystemInterface"].map(f => `System/${f}.qml`) },
        { id: "services", name: I18nService.tr("Services"), canonical: "Services", icon: "cloud", description: I18nService.tr("Weather, media, search"), component: "Services/ServicesSettings.qml",
          files: ["ServicesSettings", "ServicesWeather", "ServicesSearch", "ServicesNetwork", "ServicesMedia", "ServicesLyrics"].map(f => `Services/${f}.qml`) },
        { id: "about", name: I18nService.tr("About"), canonical: "About", icon: "info", description: I18nService.tr("Shell and system information"), component: "About/AboutSettings.qml",
          files: ["AboutSettings", "AboutMainView", "AboutUpdate", "AboutDependency", "AboutCredits"].map(f => `About/${f}.qml`) },
        // from the picture in the header, not in the list
        { id: "profile", name: I18nService.tr("Profile"), canonical: "Profile", icon: "person", visible: false, component: "Profile/ProfileSettings.qml",
          files: ["ProfileSettings", "PrAvatar", "PrIdentity", "PrPresets"].map(f => `Profile/${f}.qml`) }
    ]

    function indexOf(id: string): int { return root.list.findIndex(p => p.id === id); }

    /** Opens Settings at a page; `search` scrolls to that text and highlights it. */
    function open(id: string, search: string): void {
        GlobalStates.settingsPageIndex = Math.max(0, root.indexOf(id));
        SearchRegistry.currentSearch = "";
        if (search) SearchRegistry.currentSearch = search;
        GlobalStates.activateSettings();
        root.opened(GlobalStates.settingsPageIndex);
    }
}
