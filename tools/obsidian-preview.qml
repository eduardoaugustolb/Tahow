import QtQuick
import QtQuick.Window
import Quickshell
import "./shell" as Tahow

ShellRoot {
    Connections {
        target: Tahow.Host
        function onPrepareRequested(screen, kind, value) {
            Tahow.Host.prepared(screen, kind, value);
        }
    }
    Window {
        width: 660; height: 560
        minimumWidth: Math.max(660, island.target.width + 64)
        minimumHeight: Math.max(560, island.target.height + 100)
        visible: true
        title: "Tahow Obsidian"
        color: "#020205"

        Rectangle {
            id: background
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#020205" }
                GradientStop { position: 0.62; color: "#05091d" }
                GradientStop { position: 0.87; color: "#0b1537" }
                GradientStop { position: 1; color: "#020205" }
            }
        }
        ShaderEffectSource { id: blurredSource; sourceItem: background; visible: false; mipmap: true }
        Tahow.Island {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            y: 55
            screenName: "obsidian-preview"
            previewBackdrop: blurredSource
            previewBackdropRect: Qt.rect(x / background.width, y / background.height, width / background.width, height / background.height)
        }
        Component.onCompleted: Tahow.Hub.commitTab(island.screenName, 0)
    }
}
