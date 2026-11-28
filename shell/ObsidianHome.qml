import QtQuick
import QtQuick.Controls.Basic as Controls

Column {
    id: root
    required property string screenName
    spacing: 12

    Widget {
        width: parent.width
        height: 146
        radius: 36
        pad: 20

        Rectangle {
            id: dial
            width: 94; height: 94; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            border.color: "#777f8085"
            gradient: Gradient {
                GradientStop { position: 0; color: "#85222024" }
                GradientStop { position: 1; color: "#8737393d" }
            }
            Repeater {
                model: 12
                Item {
                    required property int index
                    anchors.fill: parent
                    rotation: index * 30
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 7; width: 2; height: 5; radius: 1
                        color: "#c9c9cb"
                    }
                }
            }
            component Hand: Item {
                anchors.fill: parent
                property int length
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.verticalCenter
                    width: 3; height: parent.length; radius: 1.5
                    color: "#ececee"
                }
            }
            Hand { length: 22; rotation: 30 * Hub.now.getHours() + 0.5 * Hub.now.getMinutes() }
            Hand { length: 34; rotation: 6 * Hub.now.getMinutes() }
            Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 4; color: "#ececee" }
        }
        Column {
            anchors.left: dial.right
            anchors.leftMargin: 20
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Txt {
                width: parent.width
                sourceText: I18n.locale.toString(Hub.now, "ddd, d MMM")
                size: 16; color: Theme.fg2; elide: Text.ElideRight
            }
            Row {
                spacing: 8
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Config.island.weather && Hub.wTemp ? Hub.weatherSymbol(Hub.wDesc) : "schedule"
                    size: 22
                }
                Txt {
                    sourceText: Config.island.weather && Hub.wTemp ? Hub.wTemp : Hub.clockTextSec
                    size: 24; weight: Font.DemiBold
                }
            }
            Txt {
                visible: Config.island.weather && !!Hub.wPlace
                width: parent.width
                sourceText: Hub.wPlace
                size: 13; color: Theme.fg2; elide: Text.ElideRight
            }
        }
    }

    Widget {
        width: parent.width
        height: 82
        radius: 30
        pad: 18
        Column {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Txt { sourceText: "Timer"; size: 14; color: Theme.fg2 }
            Txt { sourceText: Hub.fmtSw((Hub.timerActive ? Hub.timerLeft : Hub.timerSet) * 1000); size: 20 }
        }
        ObsidianButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.tr(Hub.timerRunning ? "Pause" : "Start")
            glyph: Hub.timerRunning ? "pause" : "play_arrow"
            onClicked: Hub.timerToggle()
        }
    }

    ObsidianButton {
        width: parent.width
        height: 48
        text: I18n.tr("Search applications")
        glyph: "search"
        onClicked: Hub.openLauncher(root.screenName)
    }

    component ObsidianButton: Controls.Button {
        id: control
        required property string glyph
        implicitHeight: 38
        leftPadding: 14
        rightPadding: 14
        background: Widget {
            radius: height / 2
            opacity: control.down ? 0.7 : 1
            border.color: control.activeFocus || control.hovered ? "#d4d4d6" : "#80767880"
        }
        contentItem: Row {
            spacing: 8
            Icon { anchors.verticalCenter: parent.verticalCenter; text: control.glyph; size: 17 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: control.text
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 14
            }
        }
    }
}
