import "../../core"
import "../../services"
import "../../widgets"
import "../../core/functions" as Functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt.labs.folderlistmodel
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io

/** The wallpaper screen: what is being picked, where from, and the previews. */
Item {
    id: mainSelector
    readonly property var scalingNames: /*tr*/ ["fill", "stretch", "fit", "cover"]
    function scalingName(id) { return I18nService.capital(I18nService.tr(id)); }

    focus: true
    Keys.onEscapePressed: close()

    // Explicit reference for child components to avoid ReferenceError
    readonly property Item selectorItem: mainSelector

    ListModel {
        id: globalFavModel
        function refresh() {
            clear();
            const favs = Wallpapers.favorites;
            let data = [];
            for (let i = 0; i < favs.length; i++) {
                const path = favs[i];
                const name = path.split('/').pop();
                data.push({ "filePath": path, "fileName": name });
            }

            // Apply sorting
            data.sort((a, b) => {
                if (mainSelector.sortMode === "name_asc") return a.fileName.localeCompare(b.fileName);
                if (mainSelector.sortMode === "name_desc") return b.fileName.localeCompare(a.fileName);
                return 0;
            });

            for (let item of data) append(item);
        }
        Component.onCompleted: refresh()
    }
    
    Connections {
        target: Wallpapers
        function onFavoritesChanged() { globalFavModel.refresh(); }
    }


    Component.onCompleted: applySorting()

    // NA-ive collection is fully local after fetch, so search = local filename filter
    ListModel {
        id: globalNaiveFilteredModel
        function refresh() {
            clear();
            const q = mainSelector.naiveSearch.trim().toLowerCase();
            for (let i = 0; i < NaIveWallpaperService.results.count; i++) {
                const item = NaIveWallpaperService.results.get(i);
                if (q === "" || (item.filename || "").toLowerCase().indexOf(q) !== -1)
                    append(item);
            }
        }
    }

    onNaiveSearchChanged: globalNaiveFilteredModel.refresh()

    Connections {
        target: NaIveWallpaperService
        function onFetchFinished() { globalNaiveFilteredModel.refresh(); }
    }

    signal closed()
    
    property bool favMode: false
    property bool onlineMode: false
    property int onlineProviderIndex: 0 // 0 = Wallhaven, 1 = NA-ive
    readonly property bool wallhavenMode: mainSelector.onlineMode && mainSelector.onlineProviderIndex === 0
    readonly property bool naiveMode: mainSelector.onlineMode && mainSelector.onlineProviderIndex === 1
    property bool liveMode: false

    // Live wallpaper backend tab: 0 = mpvpaper (Video), 1 = Wallpaper Engine
    property int liveBackendIndex: 0
    readonly property bool showBackendTabs: MpvpaperService.isInstalled && WallpaperEngineService.isInstalled
    readonly property bool inVideoMode: liveMode && liveBackendIndex === 0
    
    // the Wallpaper Engine wallpaper whose settings are shown
    property var selectedWallpaper: null
    readonly property bool showDetails: liveMode && !inVideoMode && selectedWallpaper !== null
    readonly property string mode: liveMode ? "live" : onlineMode ? "online" : favMode ? "fav" : "local"

    // Popup state management
    property alias weSettingsPopupVisible: weSettingsPopup.visible
    property alias mpvSettingsPopupVisible: mpvSettingsPopup.visible

    function toggleWeSettingsPopup() { 
        weSettingsPopup.visible = !weSettingsPopup.visible;
        if (weSettingsPopup.visible) mpvSettingsPopup.visible = false;
    }
    function toggleMpvSettingsPopup() { 
        mpvSettingsPopup.visible = !mpvSettingsPopup.visible;
        if (mpvSettingsPopup.visible) weSettingsPopup.visible = false;
    }
    
    // Independent search states
    property string localSearch: ""
    property string wallhavenSearch: ""
    property string naiveSearch: ""
    property string liveSearch: ""
    
    // Sorting state
    property string sortMode: "name_asc" // name_asc, name_desc
    
    // Lockscreen sync state (single source of truth: Config.options.lock.useSeparateWallpaper)
    readonly property bool lockSyncEnabled: Config.ready ? (Config.options.lock ? !Config.options.lock.useSeparateWallpaper : false) : false
    readonly property bool lockSelectionDisabled: GlobalStates.wallpaperSelectorTarget === "lock" && mainSelector.lockSyncEnabled
    
    // Internal lock to prevent recursion during switching
    property bool _switchingMode: false

    function applySorting() {
        if (wallhavenMode || naiveMode) return;

        if (favMode) {
            globalFavModel.refresh();
            return;
        }

        // Local sorting via global Wallpapers service
        if (sortMode === "name_asc") {
            Wallpapers.sortField = FolderListModel.Name;
            Wallpapers.sortReversed = false;
            WallpaperEngineService.sortReversed = false;
            MpvpaperService.sortReversed = false;
        } else if (sortMode === "name_desc") {
            Wallpapers.sortField = FolderListModel.Name;
            Wallpapers.sortReversed = true;
            WallpaperEngineService.sortReversed = true;
            MpvpaperService.sortReversed = true;
        }
    }

    onSortModeChanged: applySorting()

    function switchMode(mode) {
        if (_switchingMode) return;
        _switchingMode = true;
        
        // Save current search state
        if (onlineMode) {
            if (onlineProviderIndex === 0) wallhavenSearch = searchFilter;
            else naiveSearch = searchFilter;
        } else if (liveMode) liveSearch = searchFilter;
        else localSearch = searchFilter;
        
        // Update modes
        onlineMode = (mode === "online");
        favMode = (mode === "fav");
        liveMode = (mode === "live");
        
        // Clear selection when switching modes
        selectedWallpaper = null;
        
        // Restore search state
        if (onlineMode) {
            if (onlineProviderIndex === 0) {
                searchFilter = wallhavenSearch;
                // If empty, fetch defaults
                if (searchFilter === "") WallhavenService.search("");
            } else {
                searchFilter = naiveSearch;
                NaIveWallpaperService.fetch();
                globalNaiveFilteredModel.refresh();
            }
        } else if (liveMode) {
            // Resolve to an available backend
            if (liveBackendIndex === 0 && !MpvpaperService.isInstalled) liveBackendIndex = 1;
            else if (liveBackendIndex === 1 && !WallpaperEngineService.isInstalled) liveBackendIndex = 0;
            searchFilter = liveSearch;
            if (liveBackendIndex === 0) {
                MpvpaperService.searchQuery = liveSearch;
                MpvpaperService.fetch();
            } else {
                WallpaperEngineService.searchQuery = liveSearch;
                WallpaperEngineService.fetch();
            }
        } else {
            searchFilter = localSearch;
            if (!favMode && !liveMode) {
                Wallpapers.searchQuery = localSearch;
            }
        }
        
        applySorting();
        _switchingMode = false;
    }

    function switchOnlineProvider(index) {
        if (onlineMode && index === onlineProviderIndex) return;
        _switchingMode = true;
        // Save current search state of the active provider
        if (onlineMode) {
            if (onlineProviderIndex === 0) wallhavenSearch = searchFilter;
            else naiveSearch = searchFilter;
        }
        onlineProviderIndex = index;
        onlineMode = true;
        selectedWallpaper = null;
        // Restore + fetch for the new provider
        if (onlineProviderIndex === 0) {
            searchFilter = wallhavenSearch;
            if (searchFilter === "") WallhavenService.search("");
        } else {
            searchFilter = naiveSearch;
            NaIveWallpaperService.fetch();
            globalNaiveFilteredModel.refresh();
        }
        applySorting();
        _switchingMode = false;
    }

    property alias searchFilter: headerComponent.searchFilterText
    
    function searchTyped(text) {
        if (_switchingMode) return;
        if (wallhavenMode) {
            wallhavenSearch = text;
            if (text === "") return WallhavenService.search("");
            const id = text.startsWith("wallhaven-") ? text.substring(10).trim() : "";
            if (id.length > 3) WallhavenService.search(id, true);
        } else if (naiveMode) {
            naiveSearch = text;
        } else if (liveMode) {
            liveSearch = text;
            if (inVideoMode) MpvpaperService.searchQuery = text;
            else WallpaperEngineService.searchQuery = text;
        } else {
            localSearch = text;
            Wallpapers.searchQuery = text;
        }
    }

    function searchSent(text) {
        if (!wallhavenMode) return;
        const id = text.startsWith("wallhaven-") ? text.substring(10).trim() : "";
        if (id !== "") WallhavenService.search(id, true);
        else WallhavenService.search(text);
    }

    onSelectedWallpaperChanged: {
        if (selectedWallpaper && mainSelector.liveMode && !mainSelector.inVideoMode) {
            WallpaperEngineService.fetchProperties(selectedWallpaper.folder, selectedWallpaper.id);
        }
    }

    function close() {
        Wallpapers.searchQuery = "";
        WallpaperEngineService.searchQuery = "";
        MpvpaperService.searchQuery = "";
        localSearch = "";
        wallhavenSearch = "";
        naiveSearch = "";
        liveSearch = "";
        WallhavenService.results.clear();
        NaIveWallpaperService.results.clear();
        globalNaiveFilteredModel.clear();
        mainSelector.closed()
    }
    function selectWallpaper(path) {
        // Lockscreen wallpaper selection is disabled while it is synced to the desktop wallpaper
        if (mainSelector.lockSelectionDisabled) return;

        // Stop live wallpaper backends if switching to static on desktop
        if (GlobalStates.wallpaperSelectorTarget === "desktop") {
            WallpaperEngineService.stop();
            MpvpaperService.stop();
            Wallpapers.select(path)
        } else {
            Wallpapers.selectForLockscreen(path)
        }
        mainSelector.close()
    }

    function switchLiveBackend(index) {
        if (index === liveBackendIndex) return;
        liveBackendIndex = index;
        selectedWallpaper = null;
        if (index === 0) {
            MpvpaperService.searchQuery = searchFilter;
            MpvpaperService.fetch();
        } else {
            WallpaperEngineService.searchQuery = searchFilter;
            WallpaperEngineService.fetch();
        }
    }

    property bool _randIsLock: false

    function triggerRandomWallpaper() {
        if (mainSelector.wallhavenMode || mainSelector.naiveMode || mainSelector.liveMode) return;
        if (mainSelector.lockSelectionDisabled) return;
        const isLock = GlobalStates.wallpaperSelectorTarget === "lock";
        if (mainSelector.favMode) {
            if (isLock) {
                const favs = Wallpapers.favorites.filter(p => {
                    const s = p.toLowerCase();
                    const isImg = s.endsWith(".jpg") || s.endsWith(".jpeg") || s.endsWith(".png") || s.endsWith(".webp") || s.endsWith(".avif");
                    const isWE = s.includes("431960");
                    return isImg && !isWE;
                });
                if (favs.length > 0) {
                    const idx = Math.floor(Math.random() * favs.length);
                    Wallpapers.selectForLockscreen(favs[idx]);
                    mainSelector.close();
                }
            } else {
                if (Wallpapers.selectRandomFavorite()) mainSelector.close();
            }
        } else if (Wallpapers.directory) {
            var d = Wallpapers.directory.toString();
            if (d.startsWith("file://")) d = d.substring(7);
            mainSelector._randIsLock = isLock;
            randProc.command = ["bash", "-c", `find "${d}" -maxdepth 1 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.avif" \\) | shuf -n 1`];
            randProc.running = true;
        }
    }

    Process {
        id: randProc
        command: ["true"]
        running: false
        stdout: StdioCollector { id: randOut }
        onExited: {
            var result = randOut.text.trim();
            if (result) {
                if (mainSelector._randIsLock) Wallpapers.selectForLockscreen(result);
                else Wallpapers.select(result);
                mainSelector.close();
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWallpaperSelectorTargetChanged() {
            // Revert to local mode if target becomes lockscreen while in live mode
            if (GlobalStates.wallpaperSelectorTarget === "lock" && mainSelector.liveMode) {
                mainSelector.switchMode("local");
            }
        }
    }

    function normalizePath(p) {
        let s = p.toString();
        if (s.startsWith("file://")) s = s.substring(7);
        if (s.endsWith("/")) s = s.substring(0, s.length - 1);
        return s;
    }

    Item {
        id: bgContainer
        anchors.fill: parent

        ColumnLayout {
            anchors { fill: parent; leftMargin: 14 * Appearance.effectiveScale; rightMargin: 14 * Appearance.effectiveScale }
            spacing: 12 * Appearance.effectiveScale

            WallSelHeader {
                id: headerComponent
                Layout.fillWidth: true
                mainSelector: mainSelector
            }
            WallSelSources {
                Layout.fillWidth: true
                // to the edges of the screen, so that a cut chip shows there is more
                Layout.leftMargin: -14 * Appearance.effectiveScale
                Layout.rightMargin: -14 * Appearance.effectiveScale
                leftMargin: 14 * Appearance.effectiveScale
                rightMargin: 14 * Appearance.effectiveScale
                mainSelector: mainSelector
                customFolders: Config.options.appearance.background.customFolders || []
            }
            WallSelGridIsland {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !mainSelector.showDetails
                mainSelector: mainSelector
                naiveFilteredModel: globalNaiveFilteredModel
                favModel: globalFavModel
            }
            // only Wallpaper Engine: its wallpapers have settings of their own
            WallSelDetailsIsland {
                Layout.fillWidth: true
                Layout.fillHeight: true
                mainSelector: mainSelector
            }
        }

        // --- Global Wallpaper Engine Settings Popup ---
        MouseArea {
            id: weSettingsOverlay
            anchors.fill: parent
            visible: weSettingsPopup.visible
            z: 99
            onPressed: weSettingsPopup.visible = false
        }

        StyledRectangularShadow {
            target: weSettingsPopup
            radius: weSettingsPopup.radius
            visible: weSettingsPopup.visible
            z: 99
        }

        Rectangle {
            id: weSettingsPopup
            visible: false
            z: 100
            width: 280 * Appearance.effectiveScale
            height: weSettingsCol.implicitHeight + (24 * Appearance.effectiveScale)
            
            x: {
                let _ = visible;
                let _w = bgContainer.width;
                let p = headerComponent.weSettingsBtnItem.mapToItem(bgContainer, 0, 0);
                return Math.min(bgContainer.width - width - 12 * Appearance.effectiveScale, p.x + headerComponent.weSettingsBtnItem.width - width);
            }
            y: {
                let _ = visible;
                let _h = bgContainer.height;
                let p = headerComponent.weSettingsBtnItem.mapToItem(bgContainer, 0, 0);
                return p.y + headerComponent.weSettingsBtnItem.height + (8 * Appearance.effectiveScale);
            }

            color: Appearance.m3colors.m3surfaceContainerHigh
            radius: Appearance.rounding.small
            
            ColumnLayout {
                id: weSettingsCol
                anchors.fill: parent
                anchors.margins: 16 * Appearance.effectiveScale
                spacing: 12 * Appearance.effectiveScale
                
                StyledText {
                    text: I18nService.tr("Global Engine Settings")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }

                // FPS Slider
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4 * Appearance.effectiveScale
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Target FPS"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        StyledText { text: Math.round(fpsSlider.value); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colPrimary; font.weight: Font.Bold }
                    }
                    StyledSlider {
                        id: fpsSlider
                        Layout.fillWidth: true
                        from: 10; to: 144
                        value: Config.ready ? Config.options.wallpaperEngine.fps : 30
                        onMoved: if (Config.ready) Config.options.wallpaperEngine.fps = Math.round(value)
                    }
                }

                // Volume Slider
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4 * Appearance.effectiveScale
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Global Volume"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        StyledText { text: Math.round(volSlider.value) + "%"; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colPrimary; font.weight: Font.Bold }
                    }
                    StyledSlider {
                        id: volSlider
                        Layout.fillWidth: true
                        from: 0; to: 100
                        value: Config.ready ? Config.options.wallpaperEngine.volume : 15
                        onMoved: if (Config.ready) Config.options.wallpaperEngine.volume = Math.round(value)
                    }
                }

                // Scaling Mode
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4 * Appearance.effectiveScale
                    StyledText { text: I18nService.tr("Scaling Mode"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1 }
                    StyledComboBox {
                        id: scalingCombo
                        Layout.fillWidth: true
                        searchable: false
                        text: mainSelector.scalingName(Config.ready ? Config.options.wallpaperEngine.scaling : "fill")
                        model: ["fill", "stretch", "fit", "cover"].map(mainSelector.scalingName)
                        onAccepted: (val) => {
                            if (Config.ready) Config.options.wallpaperEngine.scaling = mainSelector.scalingNames.find(n => mainSelector.scalingName(n) === val);
                        }
                    }
                }

                // Toggles
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 8 * Appearance.effectiveScale
                    
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Mute Audio"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.silent : false
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.silent = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Disable Audio Processing"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.disableAudioProcessing : false
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.disableAudioProcessing = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Auto-Pause (Windows)"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.autoPause : true
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.autoPause = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Disable Particles"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.disableParticles : true
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.disableParticles = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Disable Parallax"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.disableParallax : false
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.disableParallax = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Disable Mouse Interaction"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.disableMouse : false
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.disableMouse = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Disable PBO (Texture Fix)"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.wallpaperEngine.noPbo : true
                            onToggled: if (Config.ready) Config.options.wallpaperEngine.noPbo = !checked
                        }
                    }
                }
                
                Item { Layout.preferredHeight: 4 * Appearance.effectiveScale }
                
                StyledText {
                    text: I18nService.tr("* Requires Apply to take full effect")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                    horizontalAlignment: Text.AlignRight; Layout.fillWidth: true
                }
            }
        }
        MouseArea {
            id: mpvSettingsOverlay
            anchors.fill: parent
            visible: mpvSettingsPopup.visible
            z: 99
            onPressed: mpvSettingsPopup.visible = false
        }


        StyledRectangularShadow {
            target: mpvSettingsPopup
            radius: mpvSettingsPopup.radius
            visible: mpvSettingsPopup.visible
            z: 99
        }

        Rectangle {
            id: mpvSettingsPopup
            visible: false
            z: 100
            width: 280 * Appearance.effectiveScale
            height: mpvSettingsCol.implicitHeight + (24 * Appearance.effectiveScale)
            
            x: {
                let _ = visible;
                let _w = bgContainer.width;
                let p = headerComponent.weSettingsBtnItem.mapToItem(bgContainer, 0, 0);
                return Math.min(bgContainer.width - width - 12 * Appearance.effectiveScale, p.x + headerComponent.weSettingsBtnItem.width - width);
            }
            y: {
                let _ = visible;
                let _h = bgContainer.height;
                let p = headerComponent.weSettingsBtnItem.mapToItem(bgContainer, 0, 0);
                return p.y + headerComponent.weSettingsBtnItem.height + (8 * Appearance.effectiveScale);
            }

            color: Appearance.m3colors.m3surfaceContainerHigh
            radius: Appearance.rounding.small
            
            ColumnLayout {
                id: mpvSettingsCol
                anchors.fill: parent
                anchors.margins: 16 * Appearance.effectiveScale
                spacing: 12 * Appearance.effectiveScale
                
                StyledText {
                    text: I18nService.tr("Video Wallpaper Settings")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }

                // Volume Slider
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4 * Appearance.effectiveScale
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Global Volume"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        StyledText { text: Math.round((Config.ready ? Config.options.mpvpaper.volume : 15)) + "%"; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colPrimary; font.weight: Font.Bold }
                    }
                    StyledSlider {
                        Layout.fillWidth: true
                        from: 0; to: 100
                        value: Config.ready ? Config.options.mpvpaper.volume : 15
                        onMoved: if (Config.ready) Config.options.mpvpaper.volume = Math.round(value)
                    }
                }

                // Playback Speed Slider
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4 * Appearance.effectiveScale
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Playback Speed"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        StyledText { text: (Config.ready ? Config.options.mpvpaper.speed : 1.0).toFixed(1) + "x"; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colPrimary; font.weight: Font.Bold }
                    }
                    StyledSlider {
                        Layout.fillWidth: true
                        from: 0.5; to: 2.0
                        stepSize: 0.1
                        value: Config.ready ? Config.options.mpvpaper.speed : 1.0
                        onMoved: if (Config.ready) Config.options.mpvpaper.speed = value
                    }
                }

                // Scaling Mode
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4 * Appearance.effectiveScale
                    StyledText { text: I18nService.tr("Scaling Mode"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1 }
                    StyledComboBox {
                        id: mpvScalingCombo
                        Layout.fillWidth: true
                        searchable: false
                        text: mainSelector.scalingName(Config.ready ? Config.options.mpvpaper.scaling : "fill")
                        model: ["fill", "fit"].map(mainSelector.scalingName)
                        onAccepted: (val) => {
                            if (Config.ready) Config.options.mpvpaper.scaling = mainSelector.scalingNames.find(n => mainSelector.scalingName(n) === val);
                        }
                    }
                }

                // Toggles
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 8 * Appearance.effectiveScale
                    
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Mute Audio"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.mpvpaper.mute : false
                            onToggled: if (Config.ready) Config.options.mpvpaper.mute = !checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: I18nService.tr("Auto-Pause (Windows)"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1; Layout.fillWidth: true }
                        AndroidToggle {
                            checked: Config.ready ? Config.options.mpvpaper.autoPause : true
                            onToggled: if (Config.ready) Config.options.mpvpaper.autoPause = !checked
                        }
                    }
                }
                
                Item { Layout.preferredHeight: 4 * Appearance.effectiveScale }
                
                StyledText {
                    text: I18nService.tr("* Requires Apply to take full effect")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                    horizontalAlignment: Text.AlignRight; Layout.fillWidth: true
                }
            }
        }
    }
}
