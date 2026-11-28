pragma Singleton
import QtQuick
import Quickshell
Singleton {
    readonly property color paper: Theme.window
    readonly property string ui: Theme.font
    readonly property bool reduceMotion: Theme.reduced
    function spotlightY(screenHeight, panelHeight, position) {
        return Math.max(px(16), (screenHeight - panelHeight) * Math.max(0, Math.min(1, position)));
    }
    function px(n) { return n; }
    function dur(n) { return Theme.reduced ? 1 : n * Config.island.fastDuration / 180; }
}
