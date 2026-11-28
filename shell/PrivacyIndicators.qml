import QtQuick
import QtQuick.Controls

Row {
    spacing: 4
    visible: enabled && Config.island.showPrivacy && (Hub.micInUse || Hub.camInUse || Hub.recording)
    Repeater {
        model: [
            { active: Hub.camInUse, tint: Theme.green, label: "Camera in use" },
            { active: Hub.micInUse, tint: Theme.orange, label: "Microphone in use" },
            { active: Hub.recording, tint: Theme.red, label: "Screen recording in progress" }
        ]
        Rectangle {
            required property var modelData
            visible: modelData.active
            width: 7
            height: width
            radius: width / 2
            color: modelData.tint
            Accessible.role: Accessible.Indicator
            Accessible.name: I18n.tr(modelData.label)
            HoverHandler { id: pointer }
            ToolTip.visible: pointer.hovered
            ToolTip.text: Accessible.name
            ToolTip.delay: 350
        }
    }
}
