pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "functions/quickToggles.js" as QuickTiles

Singleton {
    id: root
    property string filePath: Directories.shellConfigPath
    property alias options: configOptionsJsonAdapter
    property bool ready: false

    // Centralized Format Logic
    readonly property string timeFormat: {
        if (!ready) return "HH:mm"
        switch (options.time.timeStyle) {
            case "12H_pm": return "hh:mm ap"
            case "12H_PM": return "hh:mm AP"
            case "24H":    return "HH:mm"
            default:       return "HH:mm"
        }
    }

    readonly property string dateFormat: {
        if (!ready) return "ddd, dd/MM"
        switch (options.time.dateStyle) {
            case "DMY": return /*tr*/ "ddd, dd/MM"
            case "MDY": return /*tr*/ "ddd, MM/dd"
            case "YMD": return /*tr*/ "yyyy/MM/dd"
            default:    return "ddd, dd/MM"
        }
    }

    readonly property string longDateFormat: {
        if (!ready) return "ddd, d MMMM yyyy"
        switch (options.time.dateStyle) {
            case "DMY": return "ddd, d MMMM yyyy"
            case "MDY": return "ddd, MMMM d, yyyy"
            case "YMD": return "yyyy, MMMM d (ddd)"
            default:    return "ddd, d MMMM yyyy"
        }
    }

    Timer {
        id: fileReloadTimer
        interval: 50
        repeat: false
        onTriggered: configFileView.reload()
    }

    Timer {
        id: fileWriteTimer
        interval: 50
        repeat: false
        onTriggered: configFileView.writeAdapter()
    }

    FileView {
        id: configFileView
        path: root.filePath
        watchChanges: true
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        onLoaded: {
            root.ready = true;
            // hyprphone: the lock has a clock of its own, so nothing is shared with the
            // desktop's any more; a config that shared it keeps the look it had
            const clock = root.options.appearance.clock;
            if (clock.useSameStyle) {
                clock.style = clock.styleLocked;
                const fonts = root.options.appearance.clockFonts;
                fonts.desktopTimeFont = fonts.lockscreenTimeFont;
                fonts.desktopDateFont = fonts.lockscreenDateFont;
                clock.useSameStyle = false;
            }
        }
        onLoadFailed: error => {
            console.error("[Config] FileView load failed:", error);
            if (error == FileViewError.FileNotFound) {
                writeAdapter();
            }
        }

        JsonAdapter {
            id: configOptionsJsonAdapter

            // --- Time & Clock ---
            property JsonObject time: JsonObject {
                property string format: "hh:mm"
                property string dateFormat: "ddd, dd/MM"
                property string longDateFormat: "dd/MM/yyyy"
                property string timeStyle: "24H" 
                property string dateStyle: "DMY" 
                // First day of week (JS getDay convention): 0=Sunday, 1=Monday, 6=Saturday
                property int firstDayOfWeek: 1
            }

            // --- Appearance ---
            property JsonObject appearance: JsonObject {
                property real globalScale: 1.0
                property bool autoScale: true
                property JsonObject fonts: JsonObject {
                    property string main: "Google Sans Flex"
                    property string numbers: "Google Sans Flex"
                    property string title: "Google Sans Flex"
                    property string monospace: "JetBrains Mono NF"
                }
                property JsonObject clockFonts: JsonObject {
                    property string desktopTimeFont: ""
                    property string desktopDateFont: ""
                    property string lockscreenTimeFont: ""
                    property string lockscreenDateFont: ""
                }
                property list<string> widgetZ: []
                property JsonObject atAGlance: JsonObject {
                    property bool show: false
                    property bool showGreeting: true
                    property bool showDate: true
                    property bool showQuote: true
                    property real desktopX: 64
                    property real desktopY: 64
                    property real customWidth: 0
                    property string alignment: "left"
                    property string fontFamily: ""
                    property int fontSize: 24
                    property string greetingColorStyle: "primary"
                    property string dateColorStyle: "onLayer1"
                    property string quoteColorStyle: "onLayer1"
                }
property JsonObject background: JsonObject {
                property string wallpaperPath: "file://" + Directories.assetsPath + "/wallpapers/default_wallpaper.png"
                property bool darkmode: true
                property bool matugen: true
                property string matugenScheme: "scheme-content"
                property string matugenCustomColor: "#3F51B5"
                property string matugenThemeFile: ""
                property string matugenSource: "desktop"
                property string liveWallpaperPath: ""
                property string liveWallpaperBackend: "" // "wallpaperengine" | "mpvpaper" | ""
                property bool autoCycleEnabled: false
                property string autoCycleDirectory: Directories.home + "/Pictures/Wallpapers"
                property int autoCycleInterval: 30 
                property list<string> customFolders: []
                property bool showCava: false
                property real cavaOpacity: 0.15
                property int cavaBars: 50
                property string cavaStyle: "wave" // "wave" | "bars" | "mirror" | "aurora" | "dots"
                property real cavaSensitivity: 1 // shader styles only (0.5 - 3.0)
                property int cavaHeight: 260 // shader styles only (120 - 600)
                property string cavaColorSource: "theme" // "theme" | "cover"
                property string wallpaperTransition: "random"
            }
                property JsonObject screenCorners: JsonObject {
                    property int mode: 1
                    property int radius: 20
                }
                property JsonObject clock: JsonObject {
                    property string style: "digital"
                    property string styleLocked: "digital"
                    property bool showOnDesktop: true
                    property bool showDesktopDate: true
                    property bool showLockscreenDate: true
                    property bool useSameStyle: false
                    property int offsetX: 0
                    property int offsetY: -50
                    property real desktopX: -1
                    property real desktopY: -1
                    property real desktopCenterX: -1
                    property real desktopCenterY: -1
                    property real desktopRightX: -1

                    property JsonObject digital: JsonObject {
                        property bool isVertical: false
                        property string colorStyle: "primary"
                        property int fontSize: 84
                        property int dateFontSize: 24
                        property int dateGap: 4
                        property bool hideAmPm: false
                        property string alignment: "center"
                    }
                    property JsonObject digitalLocked: JsonObject {
                        property bool isVertical: false
                        property string colorStyle: "primary"
                        property int fontSize: 84
                        property int dateFontSize: 24
                        property int dateGap: 4
                        property bool hideAmPm: false
                        property string alignment: "center"
                    }
                    property JsonObject analog: JsonObject {
                        property bool constantlyRotate: false
                        property string backgroundStyle: "shape" 
                        property int sides: 12
                        property string backgroundShape: "Circle" 
                        property string shape: "Circle" 
                        property bool showMarks: true
                        property bool hourMarks: false
                        property bool timeIndicators: false
                        property string dateStyle: "bubble" 
                        property string handStyle: "modern" 
                        property string hourHandStyle: "fill" 
                        property string minuteHandStyle: "bold" 
                        property string secondHandStyle: "dot" 
                        property string dialStyle: "dots" 
                        property int size: 240
                    }
                    property JsonObject analogLocked: JsonObject {
                        property bool constantlyRotate: false
                        property string backgroundStyle: "shape"
                        property int sides: 12
                        property string backgroundShape: "Circle"
                        property string shape: "Circle"
                        property bool showMarks: true
                        property bool hourMarks: false
                        property bool timeIndicators: false
                        property string dateStyle: "bubble"
                        property string handStyle: "modern"
                        property string hourHandStyle: "fill"
                        property string minuteHandStyle: "bold"
                        property string secondHandStyle: "dot"
                        property string dialStyle: "dots"
                        property int size: 240
                    }
                    property JsonObject code: JsonObject {
                        property string valueColorStyle: "primary"
                        property string keywordColorStyle: "tertiary"
                        property string blockColorStyle: "primary"
                        property int fontSize: 18
                        property string blockType: "js"
                        property string fontFamily: "JetBrainsMono Nerd Font"
                    }
                    property JsonObject codeLocked: JsonObject {
                        property string valueColorStyle: "primary"
                        property string keywordColorStyle: "tertiary"
                        property string blockColorStyle: "primary"
                        property int fontSize: 18
                        property string blockType: "js"
                        property string fontFamily: "JetBrainsMono Nerd Font"
                    }
                    property JsonObject stacked: JsonObject {
                        property string colorStyle: "error"
                        property string textColorStyle: "onSurface"
                        property int fontSize: 84
                        property int labelFontSize: 42
                        property string fontFamily: "Google Sans Flex"
                        property string fontWeight: "Medium"
                        property string labelFontWeight: "Light"
                        property string alignment: "left"
                    }
                    property JsonObject stackedLocked: JsonObject {
                        property string colorStyle: "error"
                        property string textColorStyle: "onSurface"
                        property int fontSize: 84
                        property int labelFontSize: 42
                        property string fontFamily: "Google Sans Flex"
                        property string fontWeight: "Medium"
                        property string labelFontWeight: "Light"
                        property string alignment: "left"
                    }
                    property JsonObject text: JsonObject {
                        property int fontSize: 42
                        property int dateFontSize: 18
                        property string alignment: "center"
                        property string timeColorStyle: "onSurface"
                        property string dateColorStyle: "primary"
                    }
                    property JsonObject textLocked: JsonObject {
                        property int fontSize: 42
                        property int dateFontSize: 18
                        property string alignment: "center"
                        property string timeColorStyle: "onSurface"
                        property string dateColorStyle: "primary"
                    }
                    property JsonObject pill: JsonObject {
                        property int size: 120
                        property bool isVertical: false
                        property bool showBackground: true
                        property string timeColorStyle: "onLayer0"
                        property string dateColorStyle: "primary"
                        property string pillColorStyle: "surfaceContainerHigh"
                    }
                    property JsonObject pillLocked: JsonObject {
                        property int size: 120
                        property bool isVertical: false
                        property bool showBackground: true
                        property string timeColorStyle: "onLayer0"
                        property string dateColorStyle: "primary"
                        property string pillColorStyle: "surfaceContainerHigh"
                    }
                    property JsonObject pixel: JsonObject {
                        property bool isVertical: true
                        property int size: 100
                    }
                    property JsonObject pixelLocked: JsonObject {
                        property bool isVertical: true
                        property int size: 100
                    }
                }
                
                property JsonObject mediaWidget: JsonObject {
                    property bool showOnDesktop: false
                    property real desktopX: -1
                    property real desktopY: -1
                    property real desktopCenterX: -1
                    property real desktopCenterY: -1
                    property real desktopRightX: -1
                    property bool showLyrics: false
                    property string sizeMode: "3x2" // Supports "3x2", "2x2"
                    property string style: "default" // Supports "default", "art"
                }

                property JsonObject systemMonitor: JsonObject {
                    property bool showOnDesktop: false
                    property bool vertical: false
                    property int updateInterval: 3000
                    property real desktopX: -1
                    property real desktopY: -1
                }

                property JsonObject weatherWidget: JsonObject {
                    property bool showOnDesktop: false
                    property string sizeMode: "3x1" // Supports "1x1", "2x1", "3x1"
                    property real desktopX: -1
                    property real desktopY: -1
                }

                property JsonObject currencyWidget: JsonObject {
                    property bool showOnDesktop: false
                    property string sizeMode: "2x1" // Supports "1x1", "2x1"
                    property real desktopX: -1
                    property real desktopY: -1
                    property string baseCurrency: "IDR"
                    property string quote1: "USD"
                    property string quote2: "EUR"
                    property string quote3: "JPY"
                    property string quote4: "GBP"
                }

                property JsonObject githubWidget: JsonObject {
                    property bool showOnDesktop: false
                    property string sizeMode: "2x1" // Supports "2x1", "2x2"
                    property real desktopX: -1
                    property real desktopY: -1
                }
                
                property JsonObject lyrics: JsonObject {
                    property bool showFloatingLyrics: false
                    property bool lyricsPinned: false
                    property bool lyricsUseRomaji: false
                    property real desktopX: -1
                    property real desktopY: -1
                    property real desktopCenterX: -1
                    property real desktopCenterY: -1
                    property string fontFamily: ""
                    property int fontSize: 36
                    property int contextLines: 3
                    property real customWidth: -1
                }
            }

            // --- Language ---
            property JsonObject language: JsonObject {
                property string ui: "auto"
                property JsonObject translator: JsonObject {
                    property string sourceLanguage: "auto"
                    property string targetLanguage: "en"
                }
            }

            // --- Workspaces ---
            property JsonObject workspaces: JsonObject {
                property int max_shown: 5
                property string indicatorStyle: "pill" 
                property string indicatorLabel: "none" 
            }

            // --- Bar ---
            property JsonObject bar: JsonObject {
                property bool show_distro_icon: true
                property string distroIcon: "" 
                property string avatar_path: ""
                property bool show_network_speed: false
                property string network_speed_unit: "KB"
                property int networkSpeedInterval: 3000
            }

            // --- Status Bar ---
            property JsonObject statusBar: JsonObject {
                property string moduleStyle: "base"
                property real height: 40
                property string layoutStyle: "standard" 
                property int centeredWidth: 1200
                property string centerModule: "clock"
                property list<string> leftModules: ["distroIcon", "activeWindow", "systemMonitor"]
                property list<string> rightModules: ["networkSpeed", "sysTray", "statusIconsGroup", "battery"]
                property bool showSystemMonitorCpu: true
                property bool showSystemMonitorRam: true
                property bool showSystemMonitorSwap: false
                property bool showSystemMonitorTemp: true
                property bool showSystemMonitorText: false
                property string systemMonitorStyle: "outline"
                property string textColorMode: "adaptive" 
                property bool useGradient: true
                // 0: Off | 1: Full | 2: Hug | 3: Adaptive, tiled windows only (basic)
                property int backgroundStyle: 0
                property bool roundedCorners: true
                property string islandStyle: "pill" 
                property bool autoHide: false
                property string trayStyle: "adaptive"
                property bool showVolumeIndicator: true
                property JsonObject pcIsland: JsonObject {
                    property string visualizerStyle: "dots" // "dots", "wave", "none"
                    property bool showMediaControls: false
                }
            }

            // --- Quick Settings ---
            property JsonObject quickSettings: JsonObject {
                property bool caffeineActive: false
                property bool showPerformanceStats: false
                // Version of the tile list below; QuickToggles moves older lists over
                property int layoutVersion: 0
                property list<var> toggles: QuickTiles.PHONE_DEFAULT
                // The list as it was before the last move to a newer version
                property list<var> togglesBefore: []
                property bool autoRotate: false
                // Bluetooth was on when airplane mode turned it off
                property bool airplaneBluetooth: false
            }

            // --- Dock ---
            property JsonObject dock: JsonObject {
                property bool enable: true
                property bool autoHide: false
                property int autoHideMode: 0 
                property bool showOnlyInDesktop: true
                property int backgroundStyle: 1 
                property bool attachedRoundCorner: true
                property int hoverRegionHeight: 5
                property bool pinnedOnStartup: false
                property bool monochromeIcons: false
                property list<string> pinnedApps: ["kitty", "org.gnome.Nautilus"]
                // hyprphone: false = nothing was ever pinned or moved by hand, and the dock
                // shows what a phone has there out of the installed apps
                property bool pinsChosen: false
                // the defaults an older config was moved to, see TaskbarApps.migrate
                property int phoneVersion: 0
                property list<string> ignoredAppRegexes: ["^xwaylandvideobridge$"]
                property real scale: 1.0
                property bool showLauncher: true
                property bool showOverview: true
                property bool showScreenshots: true
                property int previewThreshold: 3
            }

            // --- Power Profile ---
            property JsonObject powerProfile: JsonObject {
                property bool enabled: false
                property string customPath: "/tmp/ryzen_mode"
            }

            // --- Night Mode ---
            property JsonObject nightMode: JsonObject {
                property bool active: false
                property int colorTemperature: 4000
                // hyprphone: services/NightTime.qml. What turns on and off with the night by
                // itself, and when it is night: "sun" (sunset to sunrise) or "own" (from, to)
                property bool autoLight: false
                property bool autoDark: false
                property string hours: "sun"
                property string from: "22:00"
                property string to: "07:00"
                // when a hand last switched them, in ms: it holds until the night changes
                property double lightHandAt: 0
                property double darkHandAt: 0
            }

            // --- Weather ---
            property JsonObject weather: JsonObject {
                property bool enable: true
                property bool showInNotificationCenter: true
                property bool autoLocation: true
                property string location: ""
                property string unit: "C" 
                property string provider: "open-meteo" 
                property bool showDailyForecast: true
                property int updateInterval: 30 
            }

            // --- Overview Panel ---
            // Separate scales: default 15% (5-50), niri 50% (10-75)
            property JsonObject overview: JsonObject {
                property bool enable: true
                property string style: "default" // "default" | "niri"
                property real scale: 0.15 // Range: 5–50%, scale for standard grid
                property real niriScale: 0.5 // Range: 10–75%, scale for Niri-style layout
                property int rows: 2
                property int columns: 5
                property bool orderRightLeft: false
                property bool orderBottomUp: false
                property bool centerIcons: true
                property real workspaceSpacing: 10 // Spacing between workspaces in pixels
            }

            // --- Notifications ---
            property JsonObject notifications: JsonObject {
                // hyprphone: as long as Android shows one. A new name for `timeout_ms`, since every
                // saved config holds that one's old default of 2 seconds.
                property int popup_ms: 5000
                property string counterStyle: "counter" 
                property string hostModule: "distroIcon"
            }

            // --- Battery ---
            property JsonObject battery: JsonObject {
                property int low: 20
                property int critical: 5
            }

            // --- Panels ---
            property JsonObject panels: JsonObject {
                property bool keep_left_sidebar_loaded: false
                property bool keep_right_sidebar_loaded: true
            }

            // --- Search & Launcher ---
            property JsonObject search: JsonObject {
                property string mathPrefix: "="
                property string webPrefix: "!"
                property string emojiPrefix: ":"
                property string clipboardPrefix: ";"
                property string filePrefix: "?"
                property string commandPrefix: ">"
                property string toolsPrefix: "."
                property string settingsPrefix: "<"
                property string iconShape: "Square"
                property bool enableGrouping: false
                property bool enableUsageTracking: true
                property JsonObject imageSearch: JsonObject {
                    property string imageSearchEngineBaseUrl: "https://lens.google.com/uploadbyurl?url="
                }
            }

            // --- Lock ---
            property JsonObject lock: JsonObject {
                property bool auto: false // the lock screen is on: when the screen turns off and at the first start
                property bool appsSleep: true // Eidolon's power service leaves the apps asleep until the unlock
                property string notifications: "full" // "full" | "apps" (who, not what) | "none"
                property bool showMediaCard: true
                property bool letters: false // the keys that opened it last time
                // its look: panels/Lock/LockLook.qml has the names
                property JsonObject clock: JsonObject {
                    property string face: "line"
                    property string color: "white"
                    property string weight: "medium" // "light" | "medium" | "bold"
                    property string side: "center" // "center" | "left"
                    property int size: 100
                    property string shape: "Circle" // behind the hands, "None" for nothing
                }
                property string weather: "none" // "none" | "date" (beside it) | "hours" (a card)
                property bool showAlarm: false
                property string message: ""
                property string leftButton: "flashlight"
                property string rightButton: "power"
                property bool useSeparateWallpaper: false
                property string wallpaperPath: ""
            }

            // --- Screen ---
            property JsonObject screen: JsonObject {
                property int offAfter: 15 // seconds without a touch, dimmed for the last 3; 0 = never
                property bool autoBrightness: true // by the light sensor, where there is one
                property real autoBias: 0 // -1 to 1, learned from the slider
            }

            // --- System ---
            property JsonObject system: JsonObject {
                property string lastUpdateCheckDate: ""
                property bool easyeffectsEnabled: false
                property bool bluetoothEnabled: true
                property bool onboardingCompleted: false
                property bool dndActive: false
                property bool unloadInactivePanels: false
                property int notificationMode: 0 // 0=Normal, 1=Silent, 2=DND
                property list<var> monitoredDisks: [ { "path": "/", "alias": "System" } ]
            }

            // --- Sounds ---
            property JsonObject sounds: JsonObject {
                property string theme: "freedesktop" // sound theme name in /usr/share/sounds
                property string notification: "" // custom notification sound file; empty = theme default
                property string alarm: "" // custom alarm sound file; empty = theme default
                property string ringtone: "" // custom timer ringtone sound file; empty = theme default
            }

            // --- Media ---
            property JsonObject media: JsonObject {
                property string priority: ""
                property bool filterDuplicatePlayers: true
                property bool showMediaCard: true
                property bool enableMediaHover: true
                property string notchMediaStyle: "mini" 
            }

            // --- Privacy ---
            property JsonObject privacy: JsonObject { property bool enable: true }

            // --- Screen Snip ---
            property JsonObject screenSnip: JsonObject { property string savePath: "" }

            // --- Region Selector ---
            property JsonObject regionSelector: JsonObject {
                property bool showOnlyOnFocusedMonitor: false
                property JsonObject targetRegions: JsonObject {
                    property bool windows: true
                    property bool layers: true
                    property bool images: true
                    property int selectionPadding: 5
                }
                property JsonObject rect: JsonObject {
                    property bool showAimLines: true
                    property int strokeWidth: 1
                    property real opacity: 0.2
                }
                property JsonObject circle: JsonObject { property int strokeWidth: 6 }
                property JsonObject annotationSymbol: JsonObject { property bool showIcons: true }
                property JsonObject annotation: JsonObject { property bool useSatty: false }
            }

            // --- Profile ---
            property JsonObject profile: JsonObject {
                property string avatarPicture: ""
                property string bannerImage: ""
                property string displayName: ""
                property string descriptionText: "::distro::"
            }

            // --- GitHub ---
            property JsonObject github: JsonObject { property string githubUsername: ""; property string githubToken: "" }

            // --- Screenshot & Recording ---
            property JsonObject screenshot: JsonObject {
                property bool autoSave: true
                property string savePath: Directories.home.replace("file://", "") + "/Pictures/Screenshots"
                property string recordPath: Directories.home.replace("file://", "") + "/Videos/Recordings"
                property bool showPreview: true
                property bool autoCopy: true
            }

            // --- Wallpaper Engine ---
            property JsonObject wallpaperEngine: JsonObject {
                property int fps: 30
                property int volume: 15
                property bool silent: false
                property bool autoPause: true
                property bool disableParticles: true
                property bool disableParallax: false
                property bool disableMouse: false
                property bool disableAudioProcessing: false
                property string scaling: "fill" // stretch, fit, fill, cover
                property bool noPbo: false
            }

            // --- Video Wallpaper (mpvpaper) ---
            property JsonObject mpvpaper: JsonObject {
                property int volume: 15
                property bool mute: false
                property bool autoPause: true
                property string scaling: "fill" // fill->panscan 1.0, fit->panscan 0.0
                property real speed: 1.0
            }

            // --- Phone (hyprphone) ---
            property JsonObject phone: JsonObject {
                // Where a newly opened app goes: "desktop" (one of its own) or "beside" the
                // windows already there. Read by config/hypr/nandoroid/desktops.lua.
                property string newApps: "desktop"
                // A pull from the top edge: "split" opens notifications on the left half and
                // quick settings on the right; "twoSwipes" opens notifications with the first
                // tiles above them, and the second swipe down brings the rest
                property string shade: "split"
                // The letters behind Ctrl in the terminal's ring, clockwise from the top
                property list<string> terminalCtrl: ["C", "R", "L", "Z", "D"]
            }

            // --- Interactions ---
            property JsonObject interactions: JsonObject {
                property JsonObject desktop: JsonObject {
                    property bool blockWhenWindowsOpen: true
                }
            }

            // --- Game Mode State ---
            property JsonObject gameModeState: JsonObject {
                property string previousLayout: ""
                property bool autoDnd: true
                property bool keepAwake: true
                property bool autoPerformance: true
                property bool prevSilent: false
                property bool prevCaffeine: false
                property string prevPowerProfile: "daily"
            }
        }
    }
}