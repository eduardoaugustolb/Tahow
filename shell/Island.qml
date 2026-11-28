pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "lib/control-center.js" as ControlCenter

// The morphing island. Picks a mode, springs to its size, crossfades pages.
Item {
    id: root
    objectName: previewing ? "tahow-island-preview" : "tahow-island"
    required property string screenName

    property var previewBackdrop: null
    property rect previewBackdropRect: Qt.rect(0, 0, 1, 1)
    property string previewMode: ""
    property string previewClock: ""
    property var previewMotion: null
    property var previewNotification: null
    readonly property bool previewing: previewMode !== ""
    readonly property var sizeMotion: previewMotion || Config.island
    readonly property string activityClock: previewClock || Config.island.activityClock

    readonly property real compactPadding: Math.max(12,Math.min(28,Config.island.compactPadding))
    readonly property bool compositorReady: surface.compositorReady
    function layoutDump() { return { mode: mode, leftPadding: idleRow.x, rightPadding: width - idleRow.x - idleRow.width, width: width, liquidReady: surface.liquidReady, liquidMix: surface.liquidMix, material: surface.materialState() }; }
    Connections { target: Hub; function onDismissed() { root.peek = false; } }
    readonly property bool focusedHere: !previewing && (!Host.focusedOutput || Host.focusedOutput === screenName)
    readonly property bool isExpanded: !previewing && Hub.expanded && Hub.expandedScreen === screenName
    readonly property bool isLauncher: !previewing && Hub.launcherOpen && Hub.launcherScreen === screenName
    property bool peek: false

    readonly property string primary: Hub.activities.length > 0 ? Hub.activities[0] : ""
    readonly property string secondary: Config.island.splitActivities && Hub.activities.length > 1 ? Hub.activities[1] : ""
    readonly property var notif: previewing ? previewNotification : Config.island.notifStyle === "island" && focusedHere && Notifs.popups.length > 0 ? Notifs.popups[0] : null

    readonly property string mode: {
        if (previewing) return previewMode;
        if (isLauncher) return "launcher";
        if (isExpanded) return "expanded";
        if (focusedHere && Hub.event !== "") return Hub.event;      // osd | workspace | device
        if (notif) return "notif";
        if (primary !== "") {
            const p = peek || (primary === "media" && Hub.trackFlash && focusedHere);
            return p ? primary + "Peek" : primary;
        }
        return peek ? "idlePeek" : "idle";
    }
    readonly property bool compact: mode === "idle" || mode === "media" || mode === "timer" || mode === "stopwatch" || mode === "recording"
    // Keep the time visible while a live activity owns the island (iOS/macOS-style split)
    readonly property bool activityCompact: compact && mode !== "idle"
    // Transient pills and notifications have no hover preview to prepare.
    readonly property bool canPeek: compact || mode.endsWith("Peek")
    readonly property bool clockSplit: root.activityClock === "split" && activityCompact
    readonly property bool inlineClock: root.activityClock === "inline"

    //                       home media controls timer
    readonly property var tabHeights: [Theme.obsidian ? 366 : 404, 312, pinnedAndUnpinnedControls ? 528 : 430, 300]
    readonly property bool pinnedAndUnpinnedControls: {
        const layout = ControlCenter.normalize(Config.island.ccLayout);
        return ControlCenter.visibleControls(layout, true).length > 0
            && ControlCenter.visibleControls(layout, false).length > 0;
    }
    readonly property bool compactObsidianHome: Theme.obsidian && Hub.tab === 0
    readonly property int dashboardInset: compactObsidianHome ? 30 : 20
    readonly property int expandedWidth: root.compactObsidianHome ? 492 : 760
    readonly property size target: {
        switch (mode) {
        case "launcher":      return Qt.size(600, launcherPage.wantedHeight);
        case "expanded":      return Qt.size(expandedWidth, tabHeights[Hub.tab] || 360);
        case "notif":         return Qt.size(470, Math.max(76, notifCard.implicitHeight + 24));
        case "osd":           return Qt.size(340, 50);
        case "device":        return Qt.size(390, 76);
        case "workspace":     return Qt.size(wsRow.implicitWidth + 44, 40);
        case "media":         return Qt.size(root.inlineClock ? 372 : 320, 38);
        case "mediaPeek":     return Qt.size(452, 176);
        case "timer":         return Qt.size(196, 38);
        case "stopwatch":     return Qt.size(206, 38);
        case "timerPeek":
        case "stopwatchPeek": return Qt.size(410, 84);
        case "recording":     return Qt.size(196, 38);
        case "recordingPeek": return Qt.size(392, 76);
        case "idlePeek":      return Qt.size(410, 66);
        default:              return Qt.size(Math.ceil(idleRow.implicitWidth) + compactPadding * 2, 36);
        }
    }

    width: target.width
    height: target.height
    MotionTransition on width { options: root.sizeMotion }
    MotionTransition on height { options: root.sizeMotion }

    // ── Hover peek with intent delay ──
    HoverHandler {
        id: hover
        enabled: !root.previewing
        onHoveredChanged: {
            if (Host.captureCount > 0) return;
            peekTimer.restart();
            Hub.holdEvent(hovered);
            Notifs.hovering = hovered && root.mode === "notif";
        }
    }
    Timer {
        id: peekTimer
        interval: hover.hovered ? Config.island.hoverDelay : 160
        onTriggered: {
            // The prepared glass texture survives preview and compact morphs.
            // Never hide or recapture the island on a hover transition.
            root.peek = root.canPeek && hover.hovered && Config.island.hoverPeek;
        }
    }


    // ── Keyboard while expanded ──
    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            if (!root.isExpanded) return;
            if (e.key === Qt.Key_Escape) Hub.expanded = false;
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) Hub.tab = (Hub.tab + 1) % 4;
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) Hub.tab = (Hub.tab + 3) % 4;
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_4) Hub.tab = e.key - Qt.Key_1;
            else if (e.key === Qt.Key_Space && Hub.player) Hub.player.togglePlaying();
            else if (e.key === Qt.Key_Comma && (e.modifiers & Qt.ControlModifier)) Hub.openSettings();
            else return;
            e.accepted = true;
        }
    }
    onIsExpandedChanged: if (isExpanded) keys.forceActiveFocus()

    // ═══════════════════════ SURFACE ═══════════════════════
    readonly property color glowColor: {
        if (Hub.recording) return Theme.red;
        if (mode === "notif" && Notifs.critical(notif)) return Theme.red;
        if ((mode === "osd" || mode === "device") && Hub.eventTinted) return Hub.eventColor;
        if (mode.startsWith("timer")) return Theme.orange;
        return Theme.live;
    }
    readonly property real glowStrength: {
        if (!Config.island.glow || isExpanded || isLauncher) return 0;
        if (Hub.recording || (mode === "notif" && Notifs.critical(notif))) return 0.45;
        if ((mode === "osd" || mode === "device") && Hub.eventTinted) return 0.35;
        if (mode.startsWith("timer")) return 0.25;
        if (Hub.playing) return 0.3;
        return 0;
    }

    Glass {
        id: surface
        useCompositor: !root.previewing && !root.previewBackdrop
        texture: root.previewBackdrop || (root.previewing ? null : Host.backdrops[Screen.name] || null)
        Binding on textureRect { when: !!root.previewBackdrop; value: root.previewBackdropRect }
        anchors.fill: parent
        radius: root.isExpanded ? (root.compactObsidianHome ? 62 : 36) : root.isLauncher ? 28 : root.height >= 60 ? 32 : root.height / 2
        shadow: !compositorReady
        glowColor: root.glowColor
        glowStrength: root.glowStrength
        shadowBlur: root.isExpanded || root.isLauncher ? 40 : 24
        shadowY: root.isExpanded || root.isLauncher ? 14 : 6
    }

    // Whole-island gestures
    MouseArea {
        anchors.fill: parent
        enabled: !root.previewing && !root.isExpanded && !root.isLauncher
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => {
            if (m.button === Qt.MiddleButton) { if (Hub.player) Hub.player.togglePlaying(); return; }
            if (m.button === Qt.RightButton) { Hub.openTab(root.screenName, 2); return; }
            if (root.mode === "notif") { Notifs.activate(root.notif); return; }
            if (root.mode.startsWith("media")) { Hub.openTab(root.screenName, 1); return; }
            if (root.mode.startsWith("timer") || root.mode.startsWith("stopwatch")) {
                Hub.timerMode = root.mode.startsWith("stopwatch") ? 1 : 0;
                Hub.openTab(root.screenName, 3);
                return;
            }
            Hub.openTab(root.screenName, 0);
        }
        onWheel: w => Hub.setVolume(Hub.volume + (w.angleDelta.y > 0 ? 0.04 : -0.04))
    }

    // ═══════════════════════ BUILDING BLOCKS ═══════════════════════
    component Page: Item {
        id: page
        property bool shown: false
        anchors.fill: parent
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        enabled: shown
        layer.enabled: false
        Behavior on opacity {
            enabled: root.previewMotion ? root.previewMotion.motion !== "reduced" : !Theme.reduced
            SequentialAnimation {
                PauseAnimation { duration: page.shown ? 70 : 0 }
                NumberAnimation { duration: root.previewMotion ? (page.shown ? root.previewMotion.mediumDuration : root.previewMotion.fastDuration) : (page.shown ? Theme.med : Theme.fast); easing.type: root.sizeMotion.easing }
            }
        }
    }

    component PulseDot: Rectangle {
        width: 8; height: 8; radius: 4
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            running: true
            NumberAnimation { to: 0.25; duration: 750; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 750; easing.type: Easing.InOutSine }
        }
    }

    component RoundBtn: Rectangle {
        id: rb
        property string icon: ""
        property color tint: Theme.fg
        property bool tinted: true
        property real size: 44
        signal clicked()
        width: size; height: size; radius: size / 2
        color: tinted ? Theme.alpha(tint, rbMa.containsMouse ? 0.32 : 0.22) : (rbMa.containsMouse ? Theme.fill3 : Theme.fill2)
        scale: rbMa.pressed ? 0.88 : 1
        MotionTransition on scale {}
        Behavior on color { enabled: !Theme.reduced; ColorAnimation { duration: 150 } }
        Icon { anchors.centerIn: parent; text: rb.icon; size: rb.size * 0.5; fill: 1; color: rb.tinted ? rb.tint : Theme.fg }
        MouseArea { id: rbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: rb.clicked() }
    }

    component TabPage: Item {
        id: tp
        property int index: 0
        readonly property bool current: Hub.tab === index
        width: parent ? parent.width : 0
        opacity: current ? 1 : 0
        visible: opacity > 0.01
        enabled: current
        transform: Translate {
            x: tp.current ? 0 : (tp.index < Hub.tab ? -40 : 40)
            MotionTransition on x {}
        }
        Behavior on opacity { NumberAnimation { duration: Theme.reduced ? 1 : 260; easing.type: Config.island.easing } }
    }

    // ═══════════════════════ PAGES ═══════════════════════
    ClippingRectangle {
        id: content
        anchors.fill: parent
        radius: surface.r
        color: "transparent"

        // ─────────── IDLE ───────────
        Page {
            shown: root.mode === "idle"
            Row {
                id: idleRow
                anchors.centerIn: parent
                spacing: 9

                Icon {
                    visible: false
                    anchors.verticalCenter: parent.verticalCenter
                    text: "music_note"; size: 15; color: Theme.fg3
                }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    sourceText: Hub.clockTextSec
                    size: 13.5
                    weight: Font.DemiBold
                }
                PrivacyIndicators { anchors.verticalCenter: parent.verticalCenter }
                Icon { visible: Notifs.dnd; text: "bedtime"; size: 15; fill: 1; color: Theme.indigo; anchors.verticalCenter: parent.verticalCenter }
                Icon { visible: Hub.caffeine; text: "coffee"; size: 15; fill: 1; color: Theme.orange; anchors.verticalCenter: parent.verticalCenter }
                Row {
                    visible: Hub.hasBattery && Config.island.showBattery
                    spacing: 3
                    anchors.verticalCenter: parent.verticalCenter
                    Txt { sourceText: Math.round(Hub.batPct * 100); size: 11.5; color: Theme.fg2; anchors.verticalCenter: parent.verticalCenter }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Hub.batteryIcon; size: 16; fill: 1; rotation: 90
                        color: Hub.batCharging ? Theme.green : Hub.batPct < 0.2 ? Theme.red : Theme.fg
                    }
                }
            }
        }

        // ─────────── IDLE PEEK ───────────
        Page {
            shown: root.mode === "idlePeek"
            Column {
                id: peekLeft
                anchors.left: parent.left
                anchors.leftMargin: root.compactPadding
                anchors.verticalCenter: parent.verticalCenter
                Row {
                    spacing: 3
                    Txt { id: peekClock; sourceText: Hub.fmtClock(Hub.now, false, false); size: 24; weight: Font.DemiBold }
                    Txt { visible: Hub.ampm !== ""; anchors.baseline: peekClock.baseline; sourceText: Hub.ampm; size: 12; weight: Font.DemiBold; color: Theme.fg2 }
                }
                Txt { sourceText: I18n.locale.toString(Hub.now, "dddd, d MMM"); size: 11.5; color: Theme.fg2 }
            }
            Column {
                anchors.right: parent.right
                anchors.rightMargin: root.compactPadding
                anchors.left: peekLeft.right
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Row {
                    anchors.right: parent.right
                    spacing: 5
                    visible: Hub.wTemp !== ""
                    Icon { text: Hub.weatherSymbol(Hub.wDesc); size: 17; fill: 1; color: Hub.weatherColor(Hub.wDesc) }
                    Txt { sourceText: Hub.wTemp + "  " + Hub.wDesc; size: 12.5; weight: Font.DemiBold; width: Math.min(implicitWidth, 190) }
                }
                Row {
                    anchors.right: parent.right
                    spacing: 6
                    IconImage {
                        visible: Hub.activeIcon !== ""
                        source: Hub.activeIcon
                        implicitSize: 15
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Txt {
                        width: Math.min(implicitWidth, 200)
                        sourceText: Hub.activeName || "Desktop"
                        size: 11.5
                        color: Theme.fg2
                    }
                    Rectangle {
                        visible: Notifs.visibleCount > 0
                        anchors.verticalCenter: parent.verticalCenter
                        height: 16; radius: 8
                        width: nb.implicitWidth + 10
                        color: Theme.red
                        Txt { id: nb; anchors.centerIn: parent; sourceText: Notifs.visibleCount; size: 10; weight: Font.Bold; color: "#ffffff" }
                    }
                }
            }
        }

        // ─────────── MEDIA (compact) ───────────
        Page {
            shown: root.mode === "media"
            ArtImage {
                id: miniArt
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 25; height: 25
                radius: Config.island.spinArt ? 12.5 : 7
                source: Hub.artUrl
                RotationAnimator on rotation {
                    from: 0; to: 360; duration: 9000
                    loops: Animation.Infinite
                    running: Config.island.spinArt && Hub.playing && root.mode === "media" && !Theme.reduced
                }
            }
            Marquee {
                anchors.left: miniArt.right
                anchors.leftMargin: 10
                anchors.right: inlineTime.visible ? inlineTime.left : miniViz.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: Hub.player ? (Hub.player.trackTitle || Hub.player.identity) : root.previewing ? I18n.tr("Preview") : ""
                size: 12.5
                weight: Font.DemiBold
                color: Hub.playing ? Theme.fg : Theme.fg2
                running: root.mode === "media"
            }
            Txt {
                id: inlineTime
                visible: root.inlineClock
                anchors.right: miniViz.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                sourceText: Hub.clockText
                size: 13
                weight: Font.DemiBold
                color: Theme.fg
            }
            Visualizer {
                id: miniViz
                visible: Hub.playing
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                count: 5
                maxHeight: 15
            }
            Icon {
                visible: !Hub.playing
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "pause"; size: 17; fill: 1; color: Theme.fg2
            }
        }

        // ─────────── MEDIA PEEK (iOS expanded live activity) ───────────
        Page {
            shown: root.mode === "mediaPeek"
            ArtImage {
                id: peekArt
                x: 18; y: 18
                width: 62; height: 62; radius: 15
                source: Hub.artUrl
                scale: Hub.playing ? 1 : 0.9
                MotionTransition on scale {}
            }
            Column {
                anchors.left: peekArt.right
                anchors.leftMargin: 14
                anchors.right: peekViz.left
                anchors.rightMargin: 12
                anchors.verticalCenter: peekArt.verticalCenter
                spacing: 2
                Marquee {
                    width: parent.width
                    text: Hub.player ? (Hub.player.trackTitle || "Unknown") : ""
                    size: 15
                    weight: Font.DemiBold
                    running: root.mode === "mediaPeek"
                }
                Txt {
                    width: parent.width
                    sourceText: Hub.player ? (Hub.player.trackArtist || Hub.player.identity) : ""
                    size: 13
                    color: Theme.fg2
                }
            }
            Visualizer {
                id: peekViz
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: peekArt.verticalCenter
                count: 6
                maxHeight: 22
                barWidth: 3.5
            }
            RowLayout {
                x: 18; y: 96
                width: parent.width - 36
                spacing: 10
                Txt { sourceText: Hub.player ? Hub.fmtTime(Hub.player.position) : "0:00"; size: 10.5; color: Theme.fg2; Layout.preferredWidth: 34 }
                SliderBar {
                    Layout.fillWidth: true
                    barHeight: 5
                    value: Hub.progress
                    color: Theme.fg
                    interactive: Hub.player !== null && Hub.player.canSeek
                    onCommitted: v => { if (Hub.player) Hub.player.position = v * Hub.player.length; }
                }
                Txt {
                    sourceText: Hub.player && Hub.player.length > 0 ? "-" + Hub.fmtTime(Hub.player.length - Hub.player.position) : ""
                    size: 10.5; color: Theme.fg2
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 120
                spacing: 18
                IconButton { icon: "fast_rewind"; size: 28; pad: 6; fill: 1; enabled: !!(Hub.player && Hub.player.canGoPrevious); onClicked: Hub.player.previous() }
                IconButton { icon: Hub.playing ? "pause" : "play_arrow"; size: 34; pad: 5; fill: 1; onClicked: Hub.player.togglePlaying() }
                IconButton { icon: "fast_forward"; size: 28; pad: 6; fill: 1; enabled: !!(Hub.player && Hub.player.canGoNext); onClicked: Hub.player.next() }
            }
        }

        // ─────────── TIMER / STOPWATCH (compact) ───────────
        Page {
            id: tCompact
            shown: root.mode === "timer" || root.mode === "stopwatch"
            readonly property bool sw: root.mode === "stopwatch"
            readonly property color tint: sw ? Theme.green : Theme.orange
            Item {
                x: 9
                width: 22; height: 22
                anchors.verticalCenter: parent.verticalCenter
                Ring {
                    anchors.fill: parent
                    thickness: 3
                    color: tCompact.tint
                    value: tCompact.sw ? (Hub.swElapsed % 60000) / 60000 : Hub.timerLeft / Math.max(1, Hub.timerTotal)
                }
                Icon {
                    anchors.centerIn: parent
                    text: tCompact.sw ? "timer" : (Hub.timerRunning ? "hourglass_top" : "pause")
                    size: 11; fill: 1
                    color: tCompact.tint
                }
            }
            Txt {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                sourceText: tCompact.sw ? Hub.fmtSw(Hub.swElapsed) : Hub.fmtTime(Hub.timerLeft)
                size: 15
                weight: Font.DemiBold
                color: tCompact.tint
            }
        }

        // ─────────── TIMER / STOPWATCH PEEK ───────────
        Page {
            id: tPeek
            shown: root.mode === "timerPeek" || root.mode === "stopwatchPeek"
            readonly property bool sw: root.mode === "stopwatchPeek"
            readonly property color tint: sw ? Theme.green : Theme.orange
            Row {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                RoundBtn {
                    icon: (tPeek.sw ? Hub.swRunning : Hub.timerRunning) ? "pause" : "play_arrow"
                    tint: tPeek.tint
                    onClicked: tPeek.sw ? Hub.swToggle() : Hub.timerToggle()
                }
                RoundBtn {
                    icon: "close"
                    tinted: false
                    onClicked: tPeek.sw ? Hub.swReset() : Hub.timerReset()
                }
            }
            Column {
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                Txt {
                    anchors.right: parent.right
                    sourceText: tPeek.sw ? "Stopwatch" : (Hub.timerRunning ? "Timer" : "Paused")
                    size: 12; color: tPeek.tint; weight: Font.DemiBold
                }
                Txt {
                    anchors.right: parent.right
                    sourceText: tPeek.sw ? Hub.fmtSw(Hub.swElapsed) : Hub.fmtTime(Hub.timerLeft)
                    size: 34; weight: Font.Normal
                    color: tPeek.tint
                }
            }
        }

        // ─────────── RECORDING ───────────
        Page {
            shown: root.mode === "recording"
            PulseDot { x: 16; anchors.verticalCenter: parent.verticalCenter; color: Theme.red }
            Txt {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                sourceText: Hub.fmtTime(Hub.recordSeconds)
                size: 14; weight: Font.DemiBold; color: Theme.red
            }
        }
        Page {
            shown: root.mode === "recordingPeek"
            RoundBtn {
                visible: Hub.ownRecording
                x: 16; anchors.verticalCenter: parent.verticalCenter
                icon: "stop"; tint: Theme.red
                activeFocusOnTab: true
                border.width: activeFocus ? 1 : 0; border.color: Theme.fg
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Stop recording")
                Accessible.onPressAction: Hub.stopRecording()
                Keys.onReturnPressed: Hub.stopRecording()
                Keys.onSpacePressed: Hub.stopRecording()
                onClicked: Hub.stopRecording()
            }
            Column {
                x: Hub.ownRecording ? 72 : 16
                anchors.verticalCenter: parent.verticalCenter
                Txt { sourceText: "Screen Recording"; size: 14; weight: Font.DemiBold }
                Txt { sourceText: Hub.ownRecording ? "Click to stop" : "Time since detected"; size: 11.5; color: Theme.fg2 }
            }
            Txt {
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                sourceText: Hub.fmtTime(Hub.recordSeconds)
                size: 24; color: Theme.red
            }
        }

        // ─────────── OSD ───────────
        Page {
            shown: root.mode === "osd"
            Icon {
                id: osdIcon
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                text: Hub.eventIcon
                size: 22
                fill: 1
                color: Hub.eventTinted ? Hub.eventColor : Theme.fg
                scale: root.mode === "osd" ? 1 : 0.6
                MotionTransition on scale {}
            }
            SliderBar {
                visible: Hub.eventValue >= 0
                anchors.left: osdIcon.right
                anchors.leftMargin: 14
                anchors.right: osdPct.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                value: Hub.eventValue
                barHeight: 7
                color: Hub.eventTinted ? Hub.eventColor : Theme.fg
                interactive: Hub.eventIcon.startsWith("volume")
                onMoved: v => Hub.setVolume(v)
            }
            Txt {
                id: osdPct
                visible: Hub.eventValue >= 0
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                horizontalAlignment: Text.AlignRight
                sourceText: Math.round(Hub.eventValue * 100)
                size: 12.5
                weight: Font.DemiBold
                color: Theme.fg2
            }
            Txt {
                visible: Hub.eventValue < 0
                anchors.left: osdIcon.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                sourceText: Hub.eventLabel
                size: 13.5
                weight: Font.DemiBold
                color: Hub.eventTinted ? Hub.eventColor : Theme.fg
            }
        }

        // ─────────── DEVICE CONNECTED (AirPods-style) ───────────
        Page {
            shown: root.mode === "device"
            Rectangle {
                id: devIcon
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 46; height: 46; radius: 23
                color: Theme.fill2
                Icon { anchors.centerIn: parent; text: Hub.eventIcon; size: 24; fill: 1 }
            }
            Column {
                anchors.left: devIcon.right
                anchors.leftMargin: 12
                anchors.right: devRing.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                Txt { sourceText: Hub.eventSub; size: 11.5; color: Theme.fg2 }
                Txt { width: parent.width; sourceText: Hub.eventLabel; size: 15; weight: Font.DemiBold }
            }
            Item {
                id: devRing
                visible: Hub.eventValue >= 0
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 40; height: 40
                Ring { anchors.fill: parent; thickness: 4; value: Hub.eventValue; color: Hub.eventValue < 0.2 ? Theme.red : Theme.green }
                Txt { anchors.centerIn: parent; sourceText: Math.round(Hub.eventValue * 100); size: 11; weight: Font.DemiBold }
            }
        }

        // ─────────── WORKSPACE ───────────
        Page {
            shown: root.mode === "workspace"
            Row {
                id: wsRow
                anchors.centerIn: parent
                spacing: 12
                Txt { sourceText: Hub.wsId; size: 14; weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
                Row {
                    spacing: 5
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: Hub.wsCount
                        Rectangle {
                            required property int index
                            readonly property bool active: Hub.wsId === index + 1
                            readonly property bool occupied: Hub.occupied.indexOf(index + 1) >= 0
                            anchors.verticalCenter: parent.verticalCenter
                            height: 7
                            width: active ? 24 : 7
                            radius: 3.5
                            color: active ? Theme.accent : occupied ? Theme.fg2 : Theme.fg3
                            MotionTransition on width {}
                            Behavior on color { enabled: !Theme.reduced; ColorAnimation { duration: 200 } }
                        }
                    }
                }
            }
        }

        // ─────────── LAUNCHER (Super+Space) ───────────
        Page {
            shown: root.mode === "launcher"
            LauncherPage {
                id: launcherPage
                anchors.fill: parent
                active: root.isLauncher
            }
        }

        // ─────────── NOTIFICATION (island style) ───────────
        Page {
            shown: root.mode === "notif"
            NotifCard {
                id: notifCard
                x: 14
                // Short, title-only notifications still use the island's 76px
                // minimum height. Center the whole card in that spare space.
                y: Math.max(12, (parent.height - implicitHeight) / 2)
                // Keep wrapping stable while the outer surface springs open.
                width: 470 - 28
                height: implicitHeight
                notif: root.notif
                variant: "island"
                showActions: hover.hovered
            }
        }

        // ─────────── EXPANDED DASHBOARD ───────────
        Page {
            shown: root.mode === "expanded"

            // blurred album art behind the Media tab
            Item {
                anchors.fill: parent
                opacity: Hub.tab === 1 && Hub.artUrl !== "" ? (Theme.dark ? 0.5 : 0.35) : 0
                visible: opacity > 0.01
                Behavior on opacity { enabled: !Theme.reduced; NumberAnimation { duration: 500 } }
                Image {
                    id: bgArt
                    anchors.fill: parent
                    source: Hub.artUrl
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 160
                    sourceSize.height: 160
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: bgArt
                    blurEnabled: true
                    blurMax: 64
                    blur: 1
                    saturation: 0.3
                }
            }

            Item {
                id: header
                x: root.dashboardInset; y: 16
                width: Math.max(0, parent.width - 2 * root.dashboardInset)
                height: 34

                Segmented {
                    id: tabs
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.compactObsidianHome ? header.height + 8 : (header.height - height) / 2
                    width: root.compactObsidianHome ? header.width
                        : Math.max(0, Math.min(400, header.width - 2 * (headerActions.width + 8)))
                    itemHeight: 30
                    currentIndex: Hub.tab
                    model: [
                        { label: "Home", icon: "home" },
                        { label: "Media", icon: "music_note" },
                        { label: "Controls", icon: "toggle_on" },
                        { label: "Timer", icon: "timer" }
                    ]
                    onActivated: i => Hub.tab = i
                }
                Row {
                    id: headerActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Item {
                        width: bell.width; height: bell.height
                        IconButton { id: bell; icon: "notifications"; size: 19; pad: 7; onClicked: Notifs.toggleCenter(root.screenName) }
                        Rectangle {
                            visible: Notifs.visibleCount > 0
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.rightMargin: 2
                            height: 15; radius: 7.5
                            width: Math.max(15, bc.implicitWidth + 8)
                            color: Theme.red
                            Txt { id: bc; anchors.centerIn: parent; sourceText: Notifs.visibleCount > 99 ? "99+" : Notifs.visibleCount; size: 9.5; weight: Font.Bold; color: "#ffffff" }
                        }
                    }
                    IconButton { icon: "settings"; size: 19; pad: 7; onClicked: Hub.openSettings() }
                }
                Txt {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    sourceText: Hub.clockTextSec
                    size: 14
                    weight: Font.DemiBold
                    color: Theme.fg2
                    visible: Hub.tab !== 0 && tray.count === 0
                }
                // system tray: left of the tab switcher
                TrayStrip {
                    id: tray
                    visible: count > 0
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    maxWidth: Math.max(0, (root.compactObsidianHome ? headerActions.x : tabs.x) - 8)
                    onActivated: Hub.expanded = false
                }
            }

            Item {
                id: tabArea
                x: root.dashboardInset
                y: root.compactObsidianHome ? header.y + tabs.y + tabs.height + 14 : 62
                width: root.expandedWidth - 2 * root.dashboardInset
                height: 420
                TabPage {
                    index: 0; height: root.tabHeights[0] - 82
                    Loader {
                        anchors.fill: parent
                        sourceComponent: Theme.obsidian ? obsidianHome : standardHome
                    }
                    Component { id: obsidianHome; ObsidianHome {} }
                    Component { id: standardHome; HomeTab { screenName: root.screenName } }
                }
                TabPage { index: 1; height: root.tabHeights[1] - 82; MediaTab { anchors.fill: parent } }
                TabPage { index: 2; height: root.tabHeights[2] - 82; ControlsTab { anchors.fill: parent } }
                TabPage { index: 3; height: root.tabHeights[3] - 82; TimerTab { anchors.fill: parent } }
            }
        }
    }

    PrivacyIndicators {
        anchors { top: parent.top; right: parent.right; topMargin: root.height > 50 ? 9 : 5; rightMargin: 18 }
        enabled: root.mode !== "idle" && !root.clockSplit
    }

    // ═══════════ CLOCK BUBBLE (time stays visible while music/timers run) ═══════════
    readonly property real surfaceRadius: surface.r
    property alias clockBubble: clockItem
    Item {
        id: clockItem
        readonly property bool shown: root.clockSplit
        width: Math.ceil(clockRow.implicitWidth) + root.compactPadding * 2
        height: 38
        anchors.verticalCenter: parent.verticalCenter
        // springs out of the island's left edge, like iOS splitting into two pills
        x: shown ? -width - 8 : 6
        scale: shown ? 1 : 0.4
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        MotionTransition on x {}
        MotionTransition on scale {}
        Behavior on opacity { enabled: !Theme.reduced; NumberAnimation { duration: 220 } }
        MotionTransition on width {}

        Glass { anchors.fill: parent; radius: 19; shadowBlur: 18; shadowY: 4; useCompositor: !root.previewing; texture: root.previewing ? null : Host.backdrops[Screen.name] || null }
        Row {
            id: clockRow
            anchors.centerIn: parent
            spacing: 6
            Txt {
                anchors.verticalCenter: parent.verticalCenter
                sourceText: Hub.clockTextSec
                size: 13.5
                weight: Font.DemiBold
            }
            PrivacyIndicators { anchors.verticalCenter: parent.verticalCenter }
            Row {
                visible: Hub.hasBattery && Config.island.showBattery
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter
                Txt { sourceText: Math.round(Hub.batPct * 100); size: 11; color: Theme.fg2; anchors.verticalCenter: parent.verticalCenter }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Hub.batteryIcon; size: 15; fill: 1; rotation: 90
                    color: Hub.batCharging ? Theme.green : Hub.batPct < 0.2 ? Theme.red : Theme.fg
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Hub.openTab(root.screenName, 0)
        }
    }

    // ═══════════ SPLIT BUBBLE (second live activity, iOS style) ═══════════
    property alias bubble: bubbleItem
    Item {
        id: bubbleItem
        readonly property bool shown: root.secondary !== "" && root.compact && root.primary !== ""
        width: 38; height: 38
        anchors.verticalCenter: parent.verticalCenter
        x: shown ? root.width + 8 : root.width - 40
        scale: shown ? 1 : 0.4
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        MotionTransition on x {}
        MotionTransition on scale {}
        Behavior on opacity { enabled: !Theme.reduced; NumberAnimation { duration: 220 } }

        Glass {
            anchors.fill: parent
            radius: 19
            shadowBlur: 18
            shadowY: 4
            glowColor: root.secondary === "recording" ? Theme.red : root.secondary === "timer" ? Theme.orange : Theme.live
            glowStrength: Config.island.glow ? 0.25 : 0
        }
        ArtImage {
            visible: root.secondary === "media"
            anchors.centerIn: parent
            width: 26; height: 26; radius: 13
            source: Hub.artUrl
            RotationAnimator on rotation {
                from: 0; to: 360; duration: 9000; loops: Animation.Infinite
                running: bubbleItem.shown && root.secondary === "media" && Hub.playing && Config.island.spinArt && !Theme.reduced
            }
        }
        Item {
            visible: root.secondary === "timer" || root.secondary === "stopwatch"
            anchors.centerIn: parent
            width: 24; height: 24
            Ring {
                anchors.fill: parent
                thickness: 3
                color: root.secondary === "stopwatch" ? Theme.green : Theme.orange
                value: root.secondary === "stopwatch" ? (Hub.swElapsed % 60000) / 60000 : Hub.timerLeft / Math.max(1, Hub.timerTotal)
            }
            Icon {
                anchors.centerIn: parent
                text: "timer"; size: 11; fill: 1
                color: root.secondary === "stopwatch" ? Theme.green : Theme.orange
            }
        }
        PulseDot { visible: root.secondary === "recording"; anchors.centerIn: parent; color: Theme.red }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Hub.openActivity(root.secondary, root.screenName)
        }
    }
}
