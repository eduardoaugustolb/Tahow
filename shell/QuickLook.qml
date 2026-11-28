import QtCore
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Popup {
    id: preview
    property url fileUrl
    property string fileName
    property string rendered: ""
    signal openFile()
    readonly property string extension: fileName.split(".").pop().toLowerCase()
    readonly property bool picture: /^(png|jpe?g|gif|webp|bmp|tiff?|avif)$/.test(extension)
    readonly property bool pdf: extension === "pdf"
    readonly property bool document: /^(txt|md|log|csv|json|xml|ya?ml|ini|conf)$/.test(extension)
    focus: true
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: parent
    width: Math.min(720, parent.width - 24)
    height: Math.min(520, parent.height - 24)
    onClosed: {
        render.running = false;
        rendered = "";
    }

    function show(url, name) {
        if (!String(url).startsWith("file:///")) return;
        fileUrl = url;
        fileName = name;
        rendered = "";
        open();
        if (pdf || document) render.running = true;
    }

    readonly property SettingsControls.Colors tones: SettingsControls.Colors {}
    background: Rectangle {
        radius: 18
        color: preview.tones.window
        border.color: Theme.alpha(preview.tones.mid, 0.6)
    }
    Process {
        id: render
        command: ["bun", decodeURIComponent(Qt.resolvedUrl("bin/quick-look.ts").toString().slice(7)),
            preview.fileUrl.toString(), preview.pdf ? "pdf" : "text"]
        stdout: StdioCollector {
            onStreamFinished: if (preview.opened || preview.visible) preview.rendered = text
        }
    }
    contentItem: ColumnLayout {
        spacing: 8
        RowLayout {
            Label {
                Layout.fillWidth: true
                text: preview.fileName
                textFormat: Text.PlainText
                color: preview.tones.windowText
                font.bold: true
                elide: Text.ElideMiddle
            }
            SettingsControls.Button { text: I18n.tr("Open"); onClicked: preview.openFile() }
            SettingsControls.Button { text: I18n.tr("Close"); onClicked: preview.close() }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Image {
                id: image
                anchors.fill: parent
                source: !preview.visible ? "" : preview.picture ? preview.fileUrl : preview.pdf ? preview.rendered : ""
                sourceSize: Qt.size(1440, 1000)
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectFit
            }
            ScrollView {
                anchors.fill: parent
                visible: preview.document && preview.rendered !== ""
                clip: true
                TextArea {
                    text: preview.document ? preview.rendered : ""
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    color: preview.tones.windowText
                    wrapMode: TextEdit.Wrap
                }
            }
            Label {
                anchors.centerIn: parent
                visible: image.status !== Image.Ready && !(preview.document && preview.rendered !== "")
                text: I18n.tr(render.running || image.status === Image.Loading ? "Loading preview…" : "Preview unavailable")
                color: preview.tones.windowText
            }
        }
    }
    Shortcut { enabled: preview.visible; sequence: "Return"; onActivated: preview.openFile() }
    Shortcut { enabled: preview.visible; sequence: "Enter"; onActivated: preview.openFile() }
}
