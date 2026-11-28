import QtQuick

// iOS widget card.
Rectangle {
    id: root
    default property alias content: inner.data
    property real pad: 14
    property bool hoverable: false
    signal clicked()

    radius: 24
    color: hoverable && ma.containsMouse ? Theme.fill2 : Theme.fill
    gradient: Theme.obsidian ? obsidianBevel : null
    Gradient {
        id: obsidianBevel
        GradientStop { position: 0; color: "#93404144" }
        GradientStop { position: 0.09; color: root.hoverable && ma.containsMouse ? "#7928292c" : "#731b1c1e" }
        GradientStop { position: 0.78; color: root.hoverable && ma.containsMouse ? "#78232327" : "#6c151619" }
        GradientStop { position: 1; color: "#79101012" }
    }
    border.width: 1
    border.color: Theme.obsidian ? "#685b5d63" : Theme.glass ? Qt.rgba(1, 1, 1, Theme.dark ? 0.09 : 0.42) : "transparent"
    scale: hoverable && ma.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: 160 } }
    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2 } }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.hoverable
        hoverEnabled: true
        cursorShape: root.hoverable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: root.pad
    }
}
