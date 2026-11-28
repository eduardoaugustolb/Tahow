pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
Singleton {
    signal prepareRequested(string screen, string kind, int value)
    signal prepared(string screen, string kind, int value)
    signal preparationCancelled()
    // Element-level requests routed through the port so lightweight companions
    // (palette, cards) never need the full Hub to close themselves or open prefs.
    signal closePaletteRequested()
    signal openSettingsRequested()
    signal openDesktopAppRequested(string app)
    signal openFolderRequested(url folder)
    function prepare(screen,kind,value) { prepareRequested(screen,kind,value); }
    // Activity bookkeeping for focus/hover guards, never a visibility policy.
    // Each capturing window controls only its own presentation.
    property int captureCount: 0
    function beginCapture() { captureCount++; }
    function endCapture() { captureCount = Math.max(0,captureCount-1); }
    property var backdrops: ({})
    function backdrop(name, texture) { const next = Object.assign({}, backdrops); if (texture) next[name] = texture; else delete next[name]; backdrops = next; }
    property var windows: []
    readonly property bool canGrab: adapter && adapter.focusGrabAvailable
    signal backgroundChanged()
    function registerWindow(window) { windows = windows.concat([window]); }
    function unregisterWindow(window) { windows = windows.filter(w => w !== window); }
    property var adapter: null
    readonly property bool desktopCaptureReady: !adapter || !("desktopCaptureReady" in adapter) || adapter.desktopCaptureReady
    readonly property bool desktopCaptureAllowed: !adapter || !("desktopCaptureAllowed" in adapter) || adapter.desktopCaptureAllowed
    readonly property string focusedOutput: adapter ? adapter.focusedOutput : (Quickshell.screens.length ? Quickshell.screens[0].name : "")
    readonly property int workspace: adapter ? adapter.workspace : 1
    readonly property var occupied: adapter ? adapter.occupied : []
    readonly property var notifications: adapter ? adapter.notifications : []
    readonly property bool ownsNotifications: !adapter
    function fullscreen(name) { return adapter ? adapter.fullscreen(name) : false; }
    property bool gameSessionActive: false
    property Process gameSessionProbe: Process {
        command: ["sh", "-c", "read pid < \"$1\" && kill -0 \"$pid\" 2>/dev/null", "tahow-game-session", (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/tahow-game-session"]
        onExited: (code) => Host.gameSessionActive = code === 0
    }
    property Timer gameSessionPoll: Timer {
        interval: 1000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!Host.gameSessionProbe.running) Host.gameSessionProbe.running = true
    }
    function launch(entry) { if (adapter) adapter.launch(entry); else entry.execute(); }
    function openSettings() { if (adapter && adapter.openSettings) adapter.openSettings(); }
}
