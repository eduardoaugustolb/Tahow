import QtQuick

Rectangle {
    id: root
    height: 192
    radius: 12
    color: tones.base
    SettingsControls.Colors { id: tones }
    Text {
        x: 12; y: 12
        text: I18n.tr("Vertical position")
        color: tones.windowText
        font.pixelSize: 13
    }
    SettingsPreviewScene {
        id: desktop
        sampleWallpaper: Config.palette.screenCapture
        anchors.horizontalCenter: parent.horizontalCenter
        y: 33; width: 228; height: 128
        Item {
            id: panel
            readonly property bool dark: Config.palette.appearance === "dark"
                || (Config.palette.appearance !== "light" && Theme.autoDark)
            readonly property color ink: dark ? "#ebebeb" : "#211c19"
            width: 660; height: 162
            anchors.horizontalCenter: parent.horizontalCenter
            y: Tokens.spotlightY(parent.height, height, position.value)
            Glass {
                anchors.fill: parent
                options: Config.palette
                tint: Config.palette.style === "black" ? (panel.dark ? "#1a1c22" : "#f4f5f8")
                    : Theme.materialTint(Config.palette, panel.dark)
                radius: 24
                useCompositor: false
                texture: desktop.wallpaperTexture
                textureRect: {
                    panel.y; desktop.width; desktop.height;
                    return desktop.sampleRect(panel);
                }
            }
            Icon { x: 22; y: 18; text: "search"; size: 22; color: panel.ink }
            Txt { x: 56; y: 16; sourceText: "Spotlight"; size: 21; color: panel.ink }
        }
    }
    SettingsControls.Range {
        id: position
        anchors.horizontalCenter: desktop.horizontalCenter
        width: desktop.width; anchors.top: desktop.bottom
        from: 0; to: 1; stepSize: 0.01
        value: Config.palette.palettePosition
        Accessible.name: I18n.tr("Vertical position")
        onMoved: Config.set("palette", "palettePosition", value)
    }
}
