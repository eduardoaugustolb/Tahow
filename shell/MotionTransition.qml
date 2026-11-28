import QtQuick

Behavior {
    id: root
    property var options: Config.island
    property bool active: true
    readonly property bool elastic: options.motion === "bouncy"
    enabled: active && options.motion !== "reduced"

    NumberAnimation {
        duration: Math.max(1, root.options.motion === "balanced"
            ? Math.round((root.options.fastDuration + root.options.mediumDuration) / 2)
            : root.options.mediumDuration)
        easing.type: root.elastic ? Easing.OutElastic : root.options.easing
        easing.period: 0.65
    }
}
