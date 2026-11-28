pragma ComponentBehavior: Bound
import QtQuick

Column {
    id: root
    required property string title
    required property var values
    required property string selectedValue
    required property Component preview
    property int previewHeight: 62
    property int previewWidth: 0
    property var label: value => I18n.tr(value)
    signal chosen(string value)
    spacing: 8

    Text {
        x: 12
        width: parent.width - 24
        text: root.title
        color: tones.windowText
        font.family: Theme.font
        font.pixelSize: 13
        wrapMode: Text.WordWrap
    }
    SettingsControls.Colors { id: tones }
    Row {
        x: 10
        width: parent.width - 20
        spacing: 6
        Repeater {
            model: root.values
            SettingsControls.Button {
                id: tile
                required property string modelData
                readonly property bool selected: root.selectedValue === modelData
                width: (parent.width - (root.values.length - 1) * parent.spacing) / root.values.length
                height: visuals.height + caption.implicitHeight + 12
                padding: 4
                hoverEnabled: true
                text: root.label(modelData)
                Accessible.selected: selected
                onClicked: root.chosen(modelData)
                contentItem: Item {
                    Loader {
                        id: visuals
                        readonly property string option: tile.modelData
                        readonly property bool previewHovered: tile.hovered
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: root.previewWidth > 0 ? Math.min(parent.width, root.previewWidth) : parent.width
                        height: root.previewHeight
                        sourceComponent: root.preview
                        enabled: false
                    }
                    Text {
                        id: caption
                        anchors.top: visuals.bottom
                        anchors.topMargin: 4
                        width: parent.width
                        text: tile.text
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        color: tile.selected ? tones.windowText : tones.placeholderText
                        font: tile.font
                    }
                }
                background: Rectangle {
                    radius: 9
                    color: tile.hovered ? tones.base : "transparent"
                    border.color: tones.highlight
                    border.width: tile.selected || tile.visualFocus ? 2 : 0
                }
            }
        }
    }
}
