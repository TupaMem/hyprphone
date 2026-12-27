import "../../../../core"
import "../../../../core/functions" as Functions
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import Qt.labs.folderlistmodel
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

/** Copies of all the settings, to go back to. */
SettingSection {
    id: root
    symbol: "bookmarks"
    title: I18nService.tr("Presets")
    also: ["Save Config", "Load Config", "Backup Settings"]
    readonly property string dir: Directories.presetsPath
    readonly property string trash: Functions.FileUtils.trimFileProtocol(Directories.cache) + "/presets-trash"

    function save(typed: string): void {
        const name = typed.trim().replace(/\s/g, "_");
        if (name === "") return;
        saving.command = ["bash", Directories.presetsScriptPath, "--save", name];
        saving.running = true;
    }
    function move(file: string, from: string, to: string): void {
        Quickshell.execDetached(["bash", "-c", 'mkdir -p "$3" && mv -- "$2/$1" "$3/"', "sh", file, from, to]);
    }
    function remove(file: string): void {
        root.move(file, root.dir, root.trash);
        SnackbarService.show(I18nService.tr("Preset deleted"), I18nService.tr("Undo"), () => root.move(file, root.trash, root.dir), SnackbarService.undoDuration);
    }

    SettingRow {
        symbol: "save"
        title: I18nService.tr("Save Current Config")
        tappable: false
        StyledTextInput {
            id: name
            implicitWidth: 150 * Appearance.effectiveScale
            implicitHeight: 44 * Appearance.effectiveScale
            inputRadius: 14
            placeholder: I18nService.tr("Preset name")
            onAccepted: store.clicked()
        }
        PhoneRoundButton {
            id: store
            symbol: "check"
            toggled: name.text.trim() !== ""
            enabled: toggled
            onClicked: { root.save(name.text); name.text = ""; }
        }
    }
    Repeater {
        model: FolderListModel {
            folder: "file://" + root.dir
            showDirs: false
            nameFilters: ["*.json"]
            sortField: FolderListModel.Time
        }
        SettingRow {
            id: preset
            required property string fileName
            required property string fileBaseName
            required property date fileModified
            symbol: "bookmark"
            title: fileBaseName.replace(/_/g, " ")
            note: isNaN(fileModified) ? "" : I18nService.tr("Saved %1").arg(I18nService.date(fileModified, I18nService.tr("MMM d, yyyy")))
            tappable: false
            PhoneRoundButton { symbol: "delete"; filled: false; onClicked: root.remove(preset.fileName) }
            RippleButton {
                implicitHeight: 44 * Appearance.effectiveScale
                implicitWidth: apply.implicitWidth + 28 * Appearance.effectiveScale
                buttonRadius: height / 2
                focusPolicy: Qt.NoFocus
                colBackground: Appearance.m3colors.m3secondaryContainer
                onClicked: {
                    GlobalStates.settingsOpen = false;
                    Quickshell.execDetached(["bash", Directories.presetsScriptPath, "--apply", preset.fileBaseName]);
                }
                StyledText { id: apply; anchors.centerIn: parent; text: I18nService.tr("Apply"); color: Appearance.m3colors.m3onSecondaryContainer }
            }
        }
    }
    Process { id: saving }
}
