import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../core/functions" as Functions
import "."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Widgets

Flickable {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    contentHeight: mainCol.implicitHeight + (48 * Appearance.effectiveScale)
    clip: true

    ScrollBar.vertical: StyledScrollBar {}

    readonly property string currentView: GlobalStates.settingsAboutView
    // for the header of the window
    readonly property string title: currentView === "update" ? I18nService.tr("Shell Update")
        : currentView === "dependency" ? I18nService.tr("Dependency Check")
        : currentView === "credits" ? I18nService.tr("Special Thanks") : I18nService.tr("About")
    function back(): bool {
        if (currentView === "main") return false;
        GlobalStates.settingsAboutView = "main";
        return true;
    }

    onCurrentViewChanged: {
        root.contentY = 0
    }

    onVisibleChanged: {
        if (!visible) GlobalStates.settingsAboutView = "main"
        if (visible && GlobalStates.settingsAboutView === "main" && !dependencyPage.isScanning) {
             dependencyPage.scanDependencies();
        }
    }

    property string _version: VersionService.version

    Component.onCompleted: {
        dependencyPage.scanDependencies();
    }

    ColumnLayout {
        id: mainCol
        width: parent.width - 10 * Appearance.effectiveScale
        spacing: 24 * Appearance.effectiveScale

        // ── Main View ──
        AboutMainView {
            visible: GlobalStates.settingsAboutView === "main"
            Layout.fillWidth: true
            version: root._version
            onPushView: (view) => GlobalStates.settingsAboutView = view
        }

        // ── Update Sub-page ──
        AboutUpdate {
            visible: GlobalStates.settingsAboutView === "update"
            Layout.fillWidth: true
        }

        // ── Dependency Sub-page ──
        AboutDependency {
            id: dependencyPage
            visible: GlobalStates.settingsAboutView === "dependency"
            Layout.fillWidth: true
        }

        // ── Credits Sub-page ──
        AboutCredits {
            visible: GlobalStates.settingsAboutView === "credits"
            Layout.fillWidth: true
        }

        Item { Layout.fillHeight: true }
    }
}
