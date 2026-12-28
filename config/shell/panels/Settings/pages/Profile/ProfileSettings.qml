import "../../../../core"
import "../../../../core/functions" as Functions
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import Qt.labs.folderlistmodel
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io

/** Who the phone belongs to, its sign, and copies of all the settings. */
SettingPage {
    id: root
    title: I18nService.tr("Profile")
    readonly property var profile: Config.options.profile
    readonly property string picture: profile.avatarPicture || Config.options.bar.avatar_path
        || (SystemInfo.userAvatarValid ? SystemInfo.userAvatarPath : "")
    readonly property real s: Appearance.effectiveScale

    SettingSection {
        symbol: "badge"
        title: I18nService.tr("Identity")

        Item {
            Layout.fillWidth: true
            Layout.bottomMargin: 10 * root.s
            implicitHeight: 112 * root.s
            Rectangle {
                id: circle
                anchors.centerIn: parent
                width: 104 * root.s
                height: width
                radius: width / 2
                color: Appearance.m3colors.m3primaryContainer
                MaterialSymbol { anchors.centerIn: parent; visible: photo.status !== Image.Ready; text: "person"; iconSize: 56 * root.s; color: Appearance.m3colors.m3onPrimaryContainer }
                Image {
                    id: photo
                    anchors.fill: parent
                    source: root.picture ? "file://" + root.picture : ""
                    sourceSize: Qt.size(2 * width, 2 * height)
                    fillMode: Image.PreserveAspectCrop
                    layer.enabled: true
                    layer.effect: OpacityMask { maskSource: Rectangle { width: circle.width; height: circle.height; radius: width / 2 } }
                }
                MouseArea { anchors.fill: parent; onClicked: picker.open("avatar") }
            }
        }
        SettingRow {
            symbol: "account_circle"
            title: I18nService.tr("Avatar Picture")
            also: ["Avatar", "Photo"]
            note: root.profile.avatarPicture ? Functions.FileUtils.shortenHomePath(root.profile.avatarPicture) : I18nService.tr("No custom avatar set")
            leads: root.profile.avatarPicture === ""
            onTapped: picker.open("avatar")
            PhoneRoundButton {
                visible: root.profile.avatarPicture !== ""
                symbol: "close"
                filled: false
                onClicked: { root.profile.avatarPicture = ""; Config.options.bar.avatar_path = ""; }
            }
        }
        InputRow {
            symbol: "person"
            title: I18nService.tr("Display Name")
            text: root.profile.displayName
            placeholder: SystemInfo.realName || SystemInfo.username
            onEntered: text => root.profile.displayName = text
        }
        ChoiceRow {
            symbol: "subject"
            title: I18nService.tr("Description Text")
            note: I18nService.tr("Shown below your display name.")
            choices: [{ value: "::distro::", text: I18nService.tr("Distro") }, { value: "::uptime::", text: I18nService.tr("Uptime") }]
            value: root.profile.descriptionText
            onChosen: value => root.profile.descriptionText = value
        }
    }

    SettingSection {
        id: signs
        symbol: "computer"
        title: I18nService.tr("Distro Icon")
        also: ["Logo"]
        folds: true
        readonly property string now: Config.options.bar.distroIcon

        GridLayout {
            Layout.fillWidth: true
            columns: 6
            uniformCellWidths: true
            columnSpacing: 6 * root.s
            rowSpacing: 6 * root.s
            Sign { value: ""; symbol: "auto_awesome" }
            Repeater {
                model: FolderListModel {
                    folder: Qt.resolvedUrl("../../../../assets/icons")
                    showDirs: false
                    nameFilters: ["*-symbolic.svg", "*-symbolic.png"]
                }
                Sign { required property string fileBaseName; value: fileBaseName }
            }
        }
        SettingRow {
            Layout.topMargin: 8 * root.s
            symbol: "folder_open"
            title: I18nService.tr("Custom Icon")
            note: signs.now.includes("/") ? Functions.FileUtils.shortenHomePath(signs.now) : ""
            leads: true
            onTapped: picker.open("sign")
        }

        component Sign: RippleButton {
            id: sign
            property string value
            property string symbol: ""
            readonly property bool current: signs.now === value
            Layout.fillWidth: true
            implicitHeight: 56 * root.s
            buttonRadius: Appearance.rounding.normal
            focusPolicy: Qt.NoFocus
            colBackground: current ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHigh
            onClicked: Config.options.bar.distroIcon = value
            MaterialSymbol { anchors.centerIn: parent; visible: sign.symbol !== ""; text: sign.symbol; iconSize: 24 * root.s; color: sign.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1 }
            CustomIcon {
                anchors.centerIn: parent
                visible: sign.symbol === ""
                width: 26 * root.s
                height: width
                source: sign.value
                colorize: true
                color: sign.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
            }
        }
    }

    PresetSection {}

    Process {
        id: picker
        property string what
        function open(which: string): void { what = which; running = true; }
        command: ["zenity", "--file-selection", "--modal", "--title=" + (what === "avatar" ? I18nService.tr("Select Avatar") : I18nService.tr("Select Custom Distro Icon")),
            "--file-filter=" + I18nService.tr("Images") + " | *.png *.svg *.jpg *.jpeg *.webp"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path === "") return;
                if (picker.what === "sign") Config.options.bar.distroIcon = path;
                else { Config.options.bar.avatar_path = path; root.profile.avatarPicture = path; }
            }
        }
    }
}
