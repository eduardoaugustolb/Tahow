import QtQuick

Rectangle {
    id: previewGroup
    required property var settingsWindow
    required property string settingKey
    required property Component preview
    property int previewHeight: 62
    property int previewWidth: 0
    width: parent.width
    height: choices.implicitHeight + 22
    radius: 12
    color: settingsWindow.group
    PreviewChoices {
        id: choices
        objectName: "choice-" + previewGroup.settingKey
        y: 11; width: parent.width
        title: I18n.tr(settingsWindow.labels[previewGroup.settingKey] || settingsWindow.label(previewGroup.settingKey))
        values: settingsWindow.choices[previewGroup.settingKey]
        selectedValue: Config.value(settingsWindow.scope, previewGroup.settingKey)
        preview: previewGroup.preview
        previewHeight: previewGroup.previewHeight
        previewWidth: previewGroup.previewWidth
        label: value => I18n.tr(previewGroup.settingKey === "iconStyle" ? settingsWindow.label(value) : value)
        onChosen: value => settingsWindow.save(previewGroup.settingKey, value)
    }
}
