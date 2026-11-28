//@ pragma UseQApplication
import Quickshell
import QtQuick
import Quickshell.Io

ShellRoot {
    Runtime {}
    SettingsControls.Colors { id: colors }

    FileView {
        id: appearance
        readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR")
        path: runtimeDir ? runtimeDir + "/tahow-appearance.json" : ""
        atomicWrites: true
        preload: false
        readonly property string paletteJson: JSON.stringify({
            dark: colors.darkAppearance,
            window: colors.window.toString(),
            text: colors.windowText.toString(),
            sidebar: colors.base.toString(),
            accent: colors.highlight.toString(),
            accentText: colors.highlightedText.toString()
        })
        function publish() {
            if (path) setText(paletteJson);
        }
        onPaletteJsonChanged: publish()
        Component.onCompleted: publish()
    }
}
