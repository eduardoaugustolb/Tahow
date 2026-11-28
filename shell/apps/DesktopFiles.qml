import ".." as Tahow
import QtCore
import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import Qt.labs.folderlistmodel

RowLayout {
    id: root
    spacing: 12
    readonly property bool narrow: width < 560

    readonly property url home: StandardPaths.writableLocation(StandardPaths.HomeLocation)
    readonly property Tahow.SettingsControls.Colors tones: Tahow.SettingsControls.Colors {}
    readonly property url parentFolder: {
        const current = folder.toString().replace(/\/+$/, "");
        return current.startsWith("file:///") ? current.slice(0, Math.max("file:///".length, current.lastIndexOf("/"))) : "";
    }
    readonly property string folderPath: decodeURIComponent(folder.toString().replace(/^file:\/\//, ""))
    readonly property int entryCount: folders.count
    property url folder: home
    property bool openFailed: false
    property var history: []
    property int historyIndex: -1

    function navigate(url) {
        openFailed = false;
        if (historyIndex < 0 || history[historyIndex].toString() !== url.toString()) {
            history = history.slice(0, historyIndex + 1).concat([url]);
            historyIndex = history.length - 1;
        }
        folder = url;
        listing.currentIndex = 0;
        listing.positionViewAtBeginning();
    }

    function revisit(index) {
        openFailed = false;
        historyIndex = index;
        folder = history[index];
        listing.currentIndex = 0;
        listing.positionViewAtBeginning();
    }

    Component.onCompleted: navigate(home)

    FolderListModel {
        id: folders
        // shortcut: Qt's FolderListModel parses the decoded local path again, remove when Qt preserves URL escapes.
        folder: root.folder.toString().replace(/%(23|3F|25)/gi, "%25$1")
        showDirsFirst: true
        sortCaseSensitive: false
    }

    Rectangle {
        Layout.fillHeight: true
        visible: !root.narrow
        Layout.preferredWidth: 170
        Layout.margins: 14
        Layout.rightMargin: 0
        radius: 14
        color: Tahow.Theme.alpha(root.tones.highlight, 0.09)
        border.color: Tahow.Theme.alpha(root.tones.mid, 0.42)

        Column {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 10
            spacing: 2

            Basic.Label {
                text: Tahow.I18n.tr("Favorites")
                leftPadding: 10
                bottomPadding: 4
                color: root.tones.placeholderText
                font.family: Tahow.Theme.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            Repeater {
                model: [
                    {label: "Home", url: root.home, icon: "home"},
                    {label: "Desktop", url: StandardPaths.writableLocation(StandardPaths.DesktopLocation), icon: "monitor"},
                    {label: "Documents", url: StandardPaths.writableLocation(StandardPaths.DocumentsLocation), icon: "description"},
                    {label: "Downloads", url: StandardPaths.writableLocation(StandardPaths.DownloadLocation), icon: "download"},
                    {label: "Pictures", url: StandardPaths.writableLocation(StandardPaths.PicturesLocation), icon: "image"}
                ]

                FileRow {
                    required property var modelData
                    readonly property bool current: root.folder.toString() === modelData.url.toString()
                    width: parent.width
                    text: Tahow.I18n.tr(modelData.label)
                    iconName: modelData.icon
                    selected: current
                    onClicked: root.navigate(modelData.url)
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.margins: 14
        Layout.leftMargin: root.narrow ? 14 : 0
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Tahow.SettingsControls.Button {
                Layout.preferredWidth: 34
                leftPadding: 0; rightPadding: 0
                Accessible.name: Tahow.I18n.tr("Back")
                contentItem: Tahow.Icon { text: "chevron_left"; size: 18; color: root.tones.windowText }
                enabled: root.historyIndex > 0
                onClicked: root.revisit(root.historyIndex - 1)
            }
            Tahow.SettingsControls.Button {
                Layout.preferredWidth: 34
                leftPadding: 0; rightPadding: 0
                Accessible.name: Tahow.I18n.tr("Forward")
                contentItem: Tahow.Icon { text: "chevron_right"; size: 18; color: root.tones.windowText }
                enabled: root.historyIndex + 1 < root.history.length
                onClicked: root.revisit(root.historyIndex + 1)
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 10
                color: "transparent"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    Tahow.Icon { text: "folder"; size: 16; color: root.tones.placeholderText }
                    Basic.Label {
                        Layout.fillWidth: true
                        text: root.folder.toString() === root.home.toString() ? Tahow.I18n.tr("Home")
                            : decodeURIComponent(root.folder.toString().replace(/\/+$/, "").split("/").pop()) || "/"
                        textFormat: Text.PlainText
                        color: root.tones.windowText
                        font.family: Tahow.Theme.font
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }
                }
            }
            Tahow.SettingsControls.Button {
                Layout.preferredWidth: 34
                leftPadding: 0; rightPadding: 0
                Accessible.name: Tahow.I18n.tr("Parent folder")
                contentItem: Tahow.Icon { text: "arrow_upward"; size: 18; color: root.tones.windowText }
                Basic.ToolTip.visible: hovered
                Basic.ToolTip.text: Accessible.name
                enabled: root.parentFolder.toString() !== "" && root.parentFolder.toString() !== root.folder.toString()
                onClicked: root.navigate(root.parentFolder)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 14
            color: Tahow.Theme.alpha(root.tones.mid, 0.11)

            GridView {
                id: listing
                anchors.fill: parent
                anchors.margins: 10
                readonly property int columns: Math.max(1, Math.floor(width / 144))
                cellWidth: Math.floor(width / columns)
                cellHeight: 132
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                clip: true
                model: folders
                Keys.onReturnPressed: currentItem?.open()
                Keys.onEnterPressed: currentItem?.open()
                Keys.onSpacePressed: currentItem?.preview()
                Basic.ScrollBar.vertical: Basic.ScrollBar {}

                delegate: Basic.ItemDelegate {
                    id: entry
                    required property int index
                    required property string fileName
                    required property url fileUrl
                    required property bool fileIsDir
                    width: listing.cellWidth
                    height: listing.cellHeight
                    topPadding: 12
                    leftPadding: 7
                    rightPadding: 7
                    focusPolicy: Qt.ClickFocus
                    Basic.ToolTip.visible: hovered
                    Basic.ToolTip.delay: 700
                    Basic.ToolTip.text: fileName
                    Accessible.name: fileName
                    Accessible.onPressAction: open()
                    background: Rectangle {
                        radius: 12
                        color: entry.hovered || (entry.GridView.isCurrentItem && listing.activeFocus)
                            ? Tahow.Theme.alpha(root.tones.highlight, 0.14) : "transparent"
                        Behavior on color {
                            enabled: !Tahow.Theme.reduced
                            ColorAnimation { duration: 240; easing.type: Easing.OutQuart }
                        }
                    }
                    contentItem: Column {
                        spacing: 7
                        Tahow.AppIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: entry.fileIsDir ? 72 : 64
                            obsidianArtwork: Qt.resolvedUrl(entry.fileIsDir ? "icons/folder-obsidian.svg" : "icons/document-obsidian.svg")
                            scale: entry.down ? 0.96 : entry.hovered ? 1.045 : 1
                            Behavior on scale {
                                enabled: !Tahow.Theme.reduced
                                NumberAnimation { duration: 240; easing.type: Easing.OutQuart }
                            }
                            fallbackColor: entry.fileIsDir ? root.tones.highlight : root.tones.placeholderText
                            fallback: entry.fileIsDir ? "folder" : "draft"
                            styleEnabled: true
                        }
                        Basic.Label {
                            width: parent.width
                            text: entry.fileName
                            textFormat: Text.PlainText
                            color: root.tones.windowText
                            font.family: Tahow.Theme.font
                            font.pixelSize: 13
                            font.weight: entry.fileIsDir ? Font.DemiBold : Font.Normal
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }

                    function open() {
                        if (fileIsDir) root.navigate(fileUrl);
                        else root.openFailed = !Qt.openUrlExternally(fileUrl);
                    }

                    function preview() {
                        if (!fileIsDir) look.show(fileUrl, fileName);
                    }
                    onClicked: {
                        listing.currentIndex = index;
                        listing.forceActiveFocus();
                    }
                    onDoubleClicked: open()
                }
            }

            Basic.Label {
                anchors.centerIn: parent
                visible: folders.status === FolderListModel.Ready && root.entryCount === 0
                text: Tahow.I18n.tr("Empty folder")
                color: root.tones.placeholderText
                font.family: Tahow.Theme.font
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Tahow.SettingsControls.Button {
                visible: root.narrow
                text: Tahow.I18n.tr("Home")
                enabled: root.folder.toString() !== root.home.toString()
                onClicked: root.navigate(root.home)
            }
            Basic.Label {
                Layout.fillWidth: true
                text: root.folderPath
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: root.tones.placeholderText
                font.family: Tahow.Theme.font
                font.pixelSize: 12
            }
        }

        Basic.Label {
            Layout.fillWidth: true
            visible: root.openFailed
            text: Tahow.I18n.tr("Could not open this file")
            color: root.tones.windowText
            font.family: Tahow.Theme.font
        }
    }

    Tahow.QuickLook {
        id: look
        onOpenFile: {
            root.openFailed = !Qt.openUrlExternally(fileUrl);
            close();
        }
        onClosed: listing.forceActiveFocus()
    }

    component FileRow: Basic.ItemDelegate {
        id: row
        required property string iconName
        property bool selected: false
        height: 38
        leftPadding: 10
        rightPadding: 8
        Accessible.name: text

        contentItem: RowLayout {
            spacing: 8
            Tahow.AppIcon {
                objectName: "tahow-file-style-icon"
                visible: Tahow.Config.general.iconStyle !== "default"
                styleEnabled: true
                fallback: row.iconName
                styleInk: root.tones.windowText
                fallbackColor: root.tones.highlight
                size: 24
            }
            Tahow.Icon {
                visible: Tahow.Config.general.iconStyle === "default"
                size: 17
                text: row.iconName
                color: row.selected ? root.tones.highlight : root.tones.placeholderText
            }
            Basic.Label {
                Layout.fillWidth: true
                text: row.text
                color: root.tones.windowText
                font.family: Tahow.Theme.font
                font.pixelSize: 13
                elide: Text.ElideMiddle
            }
        }

        background: Rectangle {
            radius: 8
            color: row.down || row.hovered || row.selected ? Tahow.Theme.alpha(root.tones.highlight, 0.14) : "transparent"
            border.width: row.visualFocus ? 2 : 0
            border.color: root.tones.highlight
        }
    }
}
