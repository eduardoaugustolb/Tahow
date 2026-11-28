import QtQuick
import "lib/backdrop.js" as Backdrop
import "lib/material.js" as Material
import QtQuick.Controls
import QtQuick.Window
import Quickshell.Wayland
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "adapters" as Adapters
FloatingWindow {
    id: win
    title: I18n.tr("Tahow Preferences")
    implicitWidth: 800; implicitHeight: 690
    minimumSize: Qt.size(700,520)
    visible: true; color: "transparent"
    onVisibleChanged: if (!visible) Hub.settingsOpen = false
    readonly property bool ryokuSession: !!Host.adapter || ryokuSocket.connected
    Socket {
        id: ryokuSocket
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/ryoku-shell.sock"
        connected: !Host.adapter
        onError: connected = false
    }
    property int page: 0
    readonly property var pages: [
        {title:"Appearance", icon:"palette", page:0, tint:"#7162bf", keys:["iconStyle"],
            searchTerms:["Icon style", "Theme", "Tahoe", "Obsidian", "Typeface"]},
        {title:"General", icon:"tune", page:4, tint:"#657185", searchTerms:["Language", "System"]},
        {title:"Glass", icon:"blur_on", page:6, tint:"#328e89"},
        {title:"Island", icon:"island", page:1, tint:"#5b76ad"},
        {title:"Spotlight", icon:"search", page:2, tint:"#788291"},
        {title:"Wallpaper", icon:"image", page:24, tint:"#6f65ab"},
        {title:"Lock Screen", icon:"lock", page:3, tint:"#486b96"},
        {title:"Notifications", icon:"notifications", page:11, tint:"#bb4661",
            searchTerms:["Focus", "Do Not Disturb"],
            keys:["notifications","notifStyle","bannerTimeout","previews","groupByApp"]},
        {title:"Sound", icon:"volume_up", page:12, tint:"#b95e38", keys:["notifSound","soundFile"]},
        {title:"Keyboard and mouse", icon:"keyboard", page:10, tint:"#667482", searchTerms:["Keyboard", "Mouse"]},
        {title:"Input panel", icon:"input_panel", page:23, tint:"#7162bf"},
        {title:"Shortcuts", icon:"bolt", page:5, tint:"#94642d"},
        {title:"Wi-Fi", icon:"wifi", page:7, tint:"#407da9", searchTerms:["Connectivity"]},
        {title:"Bluetooth", icon:"bluetooth", page:8, tint:"#516fb2", searchTerms:["Connectivity"]}
    ]
    property string pageSearch: ""
    readonly property var currentPage: pages.find(entry => entry.page === page)
    readonly property var focusKeys: ["dndAllowCritical"]
    readonly property var categorizedKeys: pages.reduce((keys, entry) => keys.concat(entry.keys || []),
        focusKeys.concat(["dnd", "focusSchedule", "focusAllowedApps", "ccLayout"]))
    readonly property var visiblePages: {
        const query = pageSearch.trim().toLowerCase();
        return pages.filter(entry => [entry.title].concat(entry.searchTerms || [])
            .some(term => I18n.tr(term).toLowerCase().includes(query)));
    }
    onPageChanged: {
        Hub.settingsConnectivity = page === 7 ? "wifi" : page === 8 ? "bt" : "";
    }
    Component.onDestruction: {
        Hub.settingsConnectivity = "";
        if (ownsCapture) Host.endCapture();
    }
    readonly property bool inputPage: page === 23
    readonly property string scope: inputPage ? "input" : page === 6 ? glassSettings.scope : (["general", "island", "palette", "lockscreen"][page] || "general")
    readonly property var visualKeys: ["style","appearance","accentSource","customAccent","glassOpacity","glassRim","innerShadow","glassAccentTint","frost","font","motion","fastDuration","mediumDuration","easing"]
    readonly property var islandKeys: visualKeys.concat(["bezel","thickness","ior","dispersion","compactPadding","topMargin","outerGaps","screenCapture","reserveSpace","overlayBar","hoverPeek","hoverDelay","splitActivities","activityClock","use24h","showAmPm","showSeconds","showBattery","showPrivacy","workspaceFlash"])
    readonly property var paletteKeys: visualKeys.concat(["dispersion","palettePosition","columns","matWidth","screenCapture","hiddenApps","pinnedApps"])
    readonly property var lockKeys: ["appearance","accentSource","customAccent","font","motion","fastDuration","mediumDuration","easing","use24h","lockFooterScale","lockRim","lockTint","lockThickness","lockIor","lockDispersion","lockEnergy","lockBezel","pamService"]
    readonly property var keys: page === 0 ? currentPage.keys.concat(visualKeys) : page === 1 ? islandKeys : page === 2 ? paletteKeys : page === 3 ? lockKeys : page === 4 ? ["language"].concat(Object.keys(Config.defaults).filter(k => !["loginFollowWallpaper", "desktopWallpaperPath", "desktopWallpaperMode"].includes(k) && (win.ryokuSession || k !== "reloadCoverFollowWallpaper") && k !== "language" && k !== "settingsAppearance" && visualKeys.indexOf(k) < 0 && islandKeys.indexOf(k) < 0 && paletteKeys.indexOf(k) < 0 && lockKeys.indexOf(k) < 0 && !categorizedKeys.includes(k))) : (currentPage?.keys || [])
    readonly property var choices: ({language:["auto","en-US","pt-BR"],style:["glass","prism","black"],iconStyle:["default","dark","clear","tinted","obsidian"],appearance:["auto","dark","light"],accentSource:["auto","wallpaper","ryoku","custom","matugen","wal","gtk"],motion:["gentle","balanced","bouncy","reduced"],settingsAppearance:["light","dark"],activityClock:["split","inline","hidden"],units:["metric","imperial"],notifStyle:["banner","island","corner"],previews:["always","never"],locationMode:["auto","manual","ip"]})
    readonly property var preferenceRows: keys.filter(key => !["appearance", "customAccent", "accentSource"].includes(key)
        && !glassSettings.glassKeys.includes(key) && (!visualChoices.includes(key) || (key === "motion" && page !== 0)))
    readonly property var visualChoices: ["iconStyle", "notifStyle", "activityClock", "motion", "palettePosition"]
    readonly property var sampleNotification: ({appName: "Tahow", summary: I18n.tr("Notifications"), body: I18n.tr("Preview"), actions: []})
    property var bindings: []
    property string shortcutSearch: ""
    readonly property var filteredBindings: bindings.filter(b => !shortcutSearch || (shortcutLabel(b.label) + " " + (b.category || "") + " " + (b.combo || b.chord || "")).toLowerCase().includes(shortcutSearch.toLowerCase().trim()))
    function shortcutLabel(label) {
        const workspace = /^Go to workspace (\d+)$/.exec(label || "");
        return workspace ? I18n.tr("Go to workspace {number}", {number: workspace[1]})
            : I18n.tr(label || "Compositor action");
    }
    function label(key) { return key.replace(/([A-Z])/g, " $1").replace(/^./, c => c.toUpperCase()); }
    function save(key, value) {
        if (typeof value === "number" && !isFinite(value)) return;
        Config.set(scope,key,value);
    }
    Shortcut { sequence: "Escape"; onActivated: Hub.settingsOpen = false }
    FileDialog {
        id: loginWallpaperPicker
        title: I18n.tr("Upload login wallpaper")
        nameFilters: [I18n.tr("Images") + " (*.png *.jpg *.jpeg *.webp *.bmp)"]
        onAccepted: {
            Config.set("general", "loginFollowWallpaper", false);
            LoginWallpaper.publish(selectedFile.toString());
        }
    }
    ColorDialog { id: picker; selectedColor: Config.value(win.scope,"customAccent"); onAccepted: Config.setValues(win.scope, {customAccent: selectedColor.toString(), accentSource: "custom"}) }
    Process {
        readonly property bool hyprland: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
        command: hyprland ? ["hyprctl", "-j", "binds"] : ["ryoku-hub", "keybinds"]
        running: win.page === 5 && (hyprland || win.ryokuSession)
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (Array.isArray(parsed)) {
                        win.bindings = parsed.map(bind => {
                            const mods = [[64, "Super"], [8, "Alt"], [4, "Ctrl"], [1, "Shift"],
                                [16, "Mod2"], [32, "Mod3"], [128, "Mod5"]];
                            const keyNames = {space: I18n.tr("Space"), left: "←", right: "→", up: "↑", down: "↓", tab: "Tab", return: "Enter", escape: "Esc"};
                            const key = keyNames[String(bind.key || "").toLowerCase()] || bind.key || String(bind.keycode);
                            const actions = {killactive: "Close window", fullscreen: "Toggle fullscreen", cyclenext: "Switch windows",
                                alterzorder: "Raise window", exec: "Run command"};
                            const action = bind.dispatcher === "workspace" && /^\d+$/.test(bind.arg)
                                ? "Go to workspace " + bind.arg : actions[bind.dispatcher] || "Compositor action";
                            return {label: bind.description || action,
                                category: bind.submap || "", combo: mods.filter(mod => bind.modmask & mod[0])
                                    .map(mod => mod[1]).concat(key).join(" + ")};
                        });
                    } else {
                        win.bindings = (parsed.categories || []).flatMap(category =>
                            (category.binds || []).map(bind => Object.assign({category: category.name}, bind)));
                    }
                } catch (_) { win.bindings = []; }
            }
        }
    }
    SettingsControls.Colors { id: colors }
    readonly property bool settingsDark: colors.darkAppearance
    readonly property color paper: colors.window
    readonly property color ink: colors.windowText
    readonly property color secondary: colors.placeholderText
    readonly property color group: colors.base
    readonly property color accent: colors.highlight
    readonly property var labels: ({iconStyle:"Icon style",activityClock:"Activity Clock",dnd:"Do Not Disturb",dndAllowCritical:"Allow critical notifications",notifStyle:"Notification style",bannerTimeout:"Banner duration (seconds)",previews:"Previews",groupByApp:"Group notifications by app",notifSound:"Notification sound",soundFile:"Sound file",reloadCoverFollowWallpaper:"Generate glass reload cover from wallpaper",language:"Language",style:"Material",appearance:"Appearance",accentSource:"Color source",customAccent:"Accent color",glassOpacity:"Glass opacity",glassRim:"Specular rim",innerShadow:"Inner shadow",glassAccentTint:"Tint glass with accent",frost:"Frost",font:"Typeface",motion:"Animation",fastDuration:"Quick transitions (ms)",mediumDuration:"Transitions (ms)",easing:"Transition curve",bezel:"Lens edge",thickness:"Refraction depth",ior:"Refractive index",dispersion:"Chromatic dispersion",palettePosition:"Vertical position",screenCapture:"Refract desktop content",use24h:"24-hour clock",compactPadding:"Compact side padding",topMargin:"Distance from top",outerGaps:"Outer spacing",hoverPeek:"Preview on hover",hoverDelay:"Hover delay (ms)",matWidth:"Application tile width",columns:"Application columns",lockFooterScale:"Login panel size",lockRim:"Password field rim",lockTint:"Password field tint",lockThickness:"Password field depth",lockIor:"Password field refraction",lockDispersion:"Password field dispersion",lockEnergy:"Password field highlight",lockBezel:"Password field bevel",pamService:"PAM service (standalone)",reserveSpace:"Reserve space for the island",overlayBar:"Float over windows"})


    component FormRow: Rectangle {
        id: form
        required property string settingKey
        readonly property var current: Config.value(win.scope, settingKey)
        readonly property var options: win.choices[settingKey] || []
        readonly property string caption: I18n.tr(settingKey === "useSystemFileManager"
            ? "Use the system file manager" : win.labels[settingKey] || win.label(settingKey))
        property bool grouped: false
        width: parent.width; height: 44; radius: grouped ? 0 : 10
        color: grouped ? "transparent" : win.group
        Label { x: 14; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 220; text: form.caption; color: win.ink; font.family: Theme.font; font.pixelSize: 13; elide: Text.ElideRight }
        SettingsControls.Toggle { anchors.right: parent.right; anchors.rightMargin: 15; anchors.verticalCenter: parent.verticalCenter; visible: typeof form.current === "boolean"; enabled: form.settingKey !== "useSystemFileManager" || !Config.useThemedFiles; checked: enabled && form.current === true; Accessible.name: form.caption; onToggled: win.save(form.settingKey,checked) }
        SettingsControls.Choice {
            Accessible.name: form.caption
            itemLabel: value => {
                if (form.settingKey === "language") return I18n.languageLabel(value, win.ryokuSession);
                if (form.settingKey === "units") return value === "metric" ? "24 °C" : "75 °F";
                return I18n.tr(value);
            }
            visible: form.options.length > 0
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            width: 170; height: 30; model: form.options; currentIndex: form.options.indexOf(form.current)
            onActivated: win.save(form.settingKey,form.options[currentIndex])
        }
        SettingsControls.Field {
            visible: form.options.length === 0 && typeof form.current !== "boolean"
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            width: 170; height: 30
            text: typeof form.current === "object" ? JSON.stringify(form.current) : String(form.current ?? "")
            Accessible.name: form.caption; horizontalAlignment: Text.AlignRight
            onEditingFinished: { if (typeof form.current === "object") { try { win.save(form.settingKey,JSON.parse(text)); } catch (_) {} } else win.save(form.settingKey,typeof form.current === "number" ? Number(text) : text); }
        }
    }

    Component {
        id: iconStylePreview
        SettingsPreviewScene {
            id: iconScene
            readonly property string option: parent.option
            desktopWidth: 74; desktopHeight: 74
            wallpaperSource: ""
            backgroundColor: win.paper
            AppIcon {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("settings-assets/nautilus.svg")
                fallback: "folder"
                fallbackColor: iconScene.option === "tinted" ? win.accent : "#397dcc"
                size: 64
                style: iconScene.option
            }
        }
    }

    Component {
        id: notificationPreview
        SettingsPreviewScene {
            id: notificationScene
            desktopWidth: 800; desktopHeight: 360
            readonly property string option: parent.option
            Island {
                id: notificationIsland
                anchors.horizontalCenter: parent.horizontalCenter
                y: Config.island.topMargin
                screenName: ""
                previewMode: notificationScene.option === "island" ? "notif" : "idle"
                previewNotification: win.sampleNotification
            }
            NotifCard {
                readonly property bool corner: notificationScene.option === "corner"
                visible: notificationScene.option !== "island"
                width: corner ? 370 : 400
                x: corner ? parent.width - width - 14 : (parent.width - width) / 2
                y: corner ? (Config.island.overlayBar ? 48 : 10) : notificationIsland.y + notificationIsland.height + 10
                notif: win.sampleNotification
                preview: true
            }
        }
    }

    Component {
        id: activityPreview
        SettingsPreviewScene {
            id: activityScene
            desktopWidth: 540; desktopHeight: 162
            Island {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: activityScene.parent.option === "split" ? clockBubble.width / 2 + 4 : 0
                screenName: ""
                previewMode: "media"
                previewClock: activityScene.parent.option
            }
        }
    }

    Component {
        id: motionPreview
        SettingsPreviewScene {
            id: motionScene
            readonly property var options: Object.assign(Config.effective(win.scope), {motion: parent.option})
            desktopWidth: 448; desktopHeight: 96
            wallpaperSource: Qt.resolvedUrl("settings-assets/lake-tahoe.webp")
            property bool expanded: false
            property bool played: false
            readonly property bool previewHovered: parent.previewHovered

            function play() {
                if (!win.materialReady || !visible || cycle.running) return;
                played = true;
                cycle.start();
            }

            onPreviewHoveredChanged: if (previewHovered) play()

            Island {
                anchors.centerIn: parent
                scale: Math.max(1, Math.min(2.65, 295 / width, 92 / height))
                screenName: ""
                previewMode: motionScene.expanded ? "idlePeek" : "idle"
                previewMotion: motionScene.options
            }
            Timer {
                interval: 180
                running: win.materialReady && motionScene.visible && !motionScene.played
                onTriggered: motionScene.play()
            }
            SequentialAnimation {
                id: cycle
                ScriptAction { script: motionScene.expanded = true }
                PauseAnimation { duration: Math.max(500, motionScene.options.mediumDuration + 160) }
                ScriptAction { script: motionScene.expanded = false }
                PauseAnimation { duration: Math.max(300, motionScene.options.mediumDuration) }
                onFinished: if (motionScene.previewHovered) motionScene.play()
            }
        }
    }

    property bool materialReady: !Config.general.screenCapture
    property bool ownsCapture: false
    Component.onCompleted: if (!materialReady) { ownsCapture = true; Host.beginCapture(); materialDelay.start(); }
    Binding { target: win.contentItem; property: "opacity"; value: win.materialReady ? 1 : 0 }
    Timer { id: materialDelay; interval: 64; onTriggered: settingsCapture.captureSource = win.screen }
    ScreencopyView {
        id: settingsCapture; width: win.screen ? win.screen.width : 1; height: win.screen ? win.screen.height : 1
        paintCursor: false; live: !win.materialReady
        onHasContentChanged: if (hasContent) { settingsTexture.scheduleUpdate(); materialFinish.start(); }
    }
    ShaderEffectSource { id: settingsTexture; sourceItem: settingsCapture; textureSize: { const s = Backdrop.size(settingsCapture.width, settingsCapture.height); return Qt.size(s.width, s.height); } live: false; visible: false; hideSource: true; mipmap: true }
    function finishMaterial() { materialReady = true; if (ownsCapture) { ownsCapture = false; Host.endCapture(); } }
    Timer { id: materialFinish; interval: 16; onTriggered: win.finishMaterial() }
    Timer { interval: 220; running: win.ownsCapture; onTriggered: win.finishMaterial() }
    readonly property color sidebarTint: settingsDark ? "#292a2e" : "#eeeff2"
    readonly property int contentInset: 20
    readonly property color divider: settingsDark ? "#414247" : "#dedfe4"
    Loader {
        anchors.fill: parent
        active: Theme.obsidian
        sourceComponent: Glass {
            radius: 14
            options: Config.general
            compositorTarget: "tahow-settings"
            shadow: false
            texture: settingsCapture.hasContent ? settingsTexture : null
            onCompositorAvailableChanged: if (compositorAvailable && win.ownsCapture) {
                materialDelay.stop();
                settingsCapture.captureSource = null;
                win.finishMaterial();
            }
        }
    }
    Rectangle { anchors.fill: parent; z: 1; radius: 14; color: "transparent"; border.color: win.settingsDark ? "#505056" : "#e8e8eb" }
    Rectangle {
        id: side; width: 226; height: parent.height
        topLeftRadius: 14; bottomLeftRadius: 14
        color: Theme.alpha(win.sidebarTint, Theme.obsidian ? 0.22 : compositor.ready ? 0.2 : 1)
        CompositorGlass {
            id: compositor; anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: parent.width + 14; target: "tahow-settings"
            discoverWhileHidden: true
            active: !Theme.obsidian && Config.general.screenCapture
            radius: 14
            prism: Config.general.style === "prism"
            bezel: Material.glassBezel(Config.general.bezel)
            thickness: Config.general.thickness * Material.glassRefraction(prism)
            ior: Config.general.ior; dispersion: Config.general.dispersion; frost: Config.general.frost
            innerShadow: Material.glassInnerShadow(Config.general.innerShadow)
            rim: Config.general.glassRim ? Config.general.rimStrength : 0
            onAvailableChanged: if (available) {
                materialDelay.stop(); settingsCapture.captureSource = null;
                win.finishMaterial();
            }
        }
        NativeGlass {
            anchors.fill: parent; visible: !Theme.obsidian && settingsCapture.hasContent && !compositor.ready
            src: settingsTexture; topLeftRadius: 14; bottomLeftRadius: 14
            tintColor: win.sidebarTint; tintAmount: 0
            prism: compositor.prism ? 1 : 0
            bezel: compositor.bezel; thickness: compositor.thickness
            ior: compositor.ior; dispersion: compositor.dispersion * Material.glassRefraction(compositor.prism); frost: compositor.frost / 5
            innerShadow: compositor.innerShadow; rim: compositor.rim
            sourceRect: { const p = side.mapToGlobal(0,0); return Qt.rect((p.x - Screen.virtualX)/Math.max(1,Screen.width),(p.y - Screen.virtualY)/Math.max(1,Screen.height),side.width/Math.max(1,Screen.width),side.height/Math.max(1,Screen.height)); }
        }
        Rectangle {
            anchors.fill: parent; topLeftRadius: side.topLeftRadius; bottomLeftRadius: side.bottomLeftRadius
            color: win.sidebarTint; opacity: Theme.obsidian ? 0 : win.settingsDark ? 0.88 : 0.90
        }
        Text {
            x: 44; y: 19; width: parent.width - x - 12
            text: I18n.tr("Tahow Preferences")
            color: win.ink; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        SettingsControls.Button {
            id: closeButton
            x: 10; y: 12; width: 28; height: 32
            text: I18n.tr("Close")
            padding: 0
            contentItem: Item {}
            background: Item {
                Rectangle {
                    anchors.centerIn: parent
                    width: 12; height: 12; radius: 6
                    color: closeButton.down ? "#d9423b" : closeButton.hovered ? "#ff746d" : "#ff5f57"
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 20; height: 20; radius: 10
                    visible: closeButton.visualFocus
                    color: "transparent"; border.width: 2; border.color: win.accent
                }
            }
            onClicked: Hub.settingsOpen = false
        }
        Rectangle { x: 12; y: 54; width: parent.width - 24; height: 30; radius: 15; color: win.group
            border.color: searchInput.activeFocus ? win.accent : win.divider
            Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; text: "search"; size: 16; color: win.secondary }
            TextInput { id: searchInput; x: 33; width: parent.width - 44; height: parent.height; verticalAlignment: TextInput.AlignVCenter; font.family: Theme.font; font.pixelSize: 13; color: win.ink; Accessible.name: I18n.tr("Search"); onTextChanged: win.pageSearch = text
                onAccepted: if (win.visiblePages.length) win.page = win.visiblePages[0].page
                Text { anchors.verticalCenter: parent.verticalCenter; visible: !parent.text; text: I18n.tr("Search"); color: win.secondary; font: parent.font }
            }
        }
        ScrollView {
            x: 12; y: 103; width: side.width - 24; height: side.height - y - 12
            contentWidth: availableWidth; clip: true
            ScrollBar.vertical: SettingsControls.Bar {}
            Column {
                width: parent.width; spacing: 2
                Repeater {
                    model: win.visiblePages
                    ItemDelegate {
                        id: entry
                        required property var modelData
                        width: parent.width; height: 32
                        leftPadding: 7; rightPadding: 7
                        text: I18n.tr(modelData.title)
                        highlighted: modelData.page === win.page
                        onClicked: win.page = modelData.page
                        background: Rectangle {
                            radius: 8
                            color: entry.highlighted ? win.accent : entry.hovered ? win.group : "transparent"
                            border.width: entry.visualFocus ? 2 : 0
                            border.color: win.accent
                        }
                        contentItem: Row {
                            spacing: 8
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20; height: 20; radius: 5
                                color: Theme.obsidian ? "#414141" : entry.modelData.tint
                                Icon {
                                    anchors.centerIn: parent
                                    text: entry.modelData.icon; size: 14
                                    color: "white"
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 28
                                text: entry.text; font.family: Theme.font; font.pixelSize: 13
                                color: entry.highlighted ? colors.highlightedText : win.ink; elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        id: main; x: side.width; width: parent.width - x; height: parent.height
        topRightRadius: 14; bottomRightRadius: 14; color: Theme.obsidian ? "transparent" : win.paper
        Text {
            x: 22; y: 17
            text: I18n.tr(win.currentPage?.title || "Appearance")
            color: win.ink; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold
        }
        Rectangle { x: win.contentInset; y: 48; width: parent.width - 2 * win.contentInset; height: 1; color: win.divider }
        readonly property int contentTop: 62
        Loader {
            x: win.contentInset; y: main.contentTop; width: parent.width - 2 * win.contentInset; height: parent.height - y - win.contentInset
            active: win.page === 7 || win.page === 8
            visible: active
            sourceComponent: win.page === 7 ? wifiSettings : bluetoothSettings
        }
        Component { id: wifiSettings; WifiPage { embedded: true } }
        Component { id: bluetoothSettings; BluetoothPage { embedded: true } }
        ScrollView {
            id: settingsScroll
            visible: win.page !== 7 && win.page !== 8
            x: win.contentInset; y: main.contentTop; width: parent.width - 2 * win.contentInset; height: parent.height - y - win.contentInset
            clip: true; contentWidth: availableWidth
            Connections {
                target: win
                function onPageChanged() { settingsScroll.contentItem.contentY = 0; }
            }
            ScrollBar.vertical: SettingsControls.Bar {}
            Column { width: parent.width; spacing: 12
                Loader {
                    active: win.page === 0
                    visible: active
                    width: parent.width
                    sourceComponent: Rectangle {
                        implicitHeight: themeChoices.implicitHeight + 22
                        radius: 12
                        color: win.group
                        PreviewChoices {
                            id: themeChoices
                            objectName: "shell-theme-choices"
                            y: 11; width: parent.width
                            title: I18n.tr("Shell theme")
                            values: ["glass", "obsidian"]
                            selectedValue: Theme.obsidian ? "obsidian" : "glass"
                            label: value => I18n.tr(value === "obsidian" ? "Obsidian" : "Tahoe")
                            previewHeight: 84
                            onChosen: value => Config.set("island", "style", value)
                            preview: Rectangle {
                                id: themePreview
                                readonly property bool obsidian: parent.option === "obsidian"
                                color: obsidian ? "#10121c" : "#647d9c"
                                radius: 7
                                Glass {
                                    anchors.centerIn: parent
                                    width: parent.width * 0.66
                                    height: themePreview.obsidian ? 62 : 34
                                    radius: themePreview.obsidian ? 16 : height / 2
                                    options: Object.assign({}, Config.island, {style: themePreview.obsidian ? "obsidian" : "glass"})
                                    followShellStyle: false
                                    tint: "#24394f"
                                    shadow: false
                                    useCompositor: false
                                    texture: null
                                    Column {
                                        anchors.centerIn: parent
                                        width: parent.width * 0.7
                                        spacing: 5
                                        Rectangle { width: parent.width; height: themePreview.obsidian ? 16 : 4; radius: height / 2; color: "#55f4f4f4" }
                                        Rectangle { visible: themePreview.obsidian; width: parent.width; height: 12; radius: height / 2; color: "#33f4f4f4" }
                                    }
                                }
                            }
                        }
                    }
                }
                Column {
                    visible: win.page === 3; width: parent.width; spacing: 10
                    Text { font.family: Theme.font; text: I18n.tr("Login wallpaper"); color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Row {
                        spacing: 12
                        SettingsControls.Button { text: I18n.tr("Upload login wallpaper"); enabled: !LoginWallpaper.busy; onClicked: loginWallpaperPicker.open() }
                        SettingsControls.Toggle {
                            visible: win.ryokuSession
                            text: I18n.tr("Follow Ryoku wallpaper")
                            checked: Config.s.loginFollowWallpaper
                            onToggled: Config.set("general", "loginFollowWallpaper", checked)
                        }
                    }
                    Text { font.family: Theme.font; width: parent.width; wrapMode: Text.WordWrap; color: win.secondary; font.pixelSize: 12; text: I18n.tr("Login wallpaper requires the Tahow login integration. Images are copied outside your home for boot access.") }
                    Text { font.family: Theme.font; width: parent.width; wrapMode: Text.WordWrap; color: win.secondary; font.pixelSize: 12; text: I18n.tr(LoginWallpaper.status) }
                }
                Loader {
                    active: win.page === 24
                    visible: active
                    width: parent.width
                    sourceComponent: WallpaperPage { ink: win.ink; secondary: win.secondary; paper: win.group; accent: win.accent }
                }
                GlassSettings {
                    id: glassSettings
                    visible: win.page === 6 || win.inputPage; width: parent.width
                    fixedScope: win.inputPage ? "input" : ""
                    paper: win.paper; ink: win.ink; secondary: win.secondary; group: win.group; accent: win.accent
                }
                Rectangle {
                    visible: win.page === 0 && !Theme.obsidian; width: parent.width; height: 94; radius: 12; color: win.group
                    Text { x: 14; y: 15; text: I18n.tr("Appearance"); font.family: Theme.font; font.pixelSize: 13; color: win.ink }
                    Row { anchors.right: parent.right; anchors.rightMargin: 14; y: 12; spacing: 12
                        Repeater { model: ["light","dark","auto"]
                            Column { id: appearance; required property string modelData; spacing: 5
                                SettingsControls.Button {
                                    id: appearanceButton
                                    readonly property bool selected: Config.value(win.scope, "appearance") === appearance.modelData
                                    width: 78; height: 52; padding: 0
                                    text: I18n.tr(win.label(appearance.modelData))
                                    Accessible.selected: selected
                                    onClicked: win.save("appearance", appearance.modelData)
                                    contentItem: Item {}
                                    background: Rectangle {
                                        radius: 8; color: "transparent"
                                        border.width: appearanceButton.selected || appearanceButton.visualFocus ? 2 : 0
                                        border.color: win.accent
                                    }
                                    Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 5; clip: true
                                        gradient: Gradient { GradientStop { position: 0; color: appearance.modelData === "dark" ? "#17337d" : "#8adbfa" } GradientStop { position: .6; color: "#167dde" } GradientStop { position: 1; color: "#1546b3" } }
                                        Rectangle { x: 11; y: 12; width: 54; height: 27; radius: 4; color: appearance.modelData === "dark" ? "#24262c" : "white"; opacity: .95
                                            Rectangle { width: 16; height: parent.height; radius: 4; color: appearance.modelData === "dark" ? "#3e4150" : "#d9edf7" }
                                            Row { x: 4; y: 4; spacing: 2; Repeater { model:["#ff6057","#ffbe2e","#29c941"]; Rectangle { required property string modelData; width:3;height:3;radius:2;color:modelData } } }
                                        }
                                        Rectangle { visible: appearance.modelData === "auto"; x: parent.width/2; width: parent.width/2; height: parent.height; color:"#131d47"; opacity:.7 }
                                    }
                                }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: appearanceButton.text; font.family: Theme.font; font.pixelSize: 11; color: appearanceButton.selected ? win.ink : win.secondary }
                            }
                        }
                    }
                }
                Loader {
                    width: parent.width
                    active: win.page === 0
                    visible: active
                    sourceComponent: PreviewGroup { settingsWindow: win; objectName: "icon-style-previews"; settingKey: "iconStyle"; preview: iconStylePreview; previewHeight: 78; previewWidth: 112 }
                }
                Column { visible: win.page === 0 && !Theme.obsidian; width: parent.width; spacing: 8
                    Text { text: I18n.tr("Accent color"); color: win.ink; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold; leftPadding: 14 }
                    Rectangle { width:parent.width;height:88;radius:12;color:win.group
                        Text { x:14;y:17;text: I18n.tr("Color");color:win.ink;font.family: Theme.font;font.pixelSize:13 }
                        Row { anchors.right:parent.right;anchors.rightMargin:14;y:13;spacing:6
                            Repeater { model:["#008aff","#9a44af","#ef4fa8","#fa3d45","#ff9513","#ffcf1e","#33bd4b","#96969a"]
                                SettingsControls.Button {
                                    id: swatch
                                    required property string modelData
                                    readonly property bool selected: Config.value(win.scope, "accentSource") === "custom"
                                        && Qt.colorEqual(Config.value(win.scope, "customAccent"), modelData)
                                    text: modelData
                                    Accessible.selected: selected
                                    width: 26; height: 26; padding: 0
                                    contentItem: Item {
                                        Rectangle { anchors.centerIn: parent; width: 20; height: 20; radius: 10; color: swatch.modelData }
                                    }
                                    background: Rectangle {
                                        radius: 13; color: "transparent"; border.color: win.ink
                                        border.width: swatch.selected || swatch.visualFocus ? 2 : 0
                                    }
                                    onClicked: Config.setValues(win.scope, {customAccent: modelData, accentSource: "custom"})
                                }
                            }
                            SettingsControls.Button {
                                id: customColor
                                text: I18n.tr("Accent color")
                                width: 26; height: 26; padding: 0
                                contentItem: Item {
                                    Rectangle {
                                        anchors.centerIn: parent; width: 20; height: 20; radius: 10
                                        gradient: Gradient {
                                            GradientStop { position: 0; color: "#ff568b" }
                                            GradientStop { position: 0.5; color: "#8e5de7" }
                                            GradientStop { position: 1; color: "#12bde8" }
                                        }
                                    }
                                }
                                background: Rectangle {
                                    radius: 13; color: "transparent"; border.color: win.ink
                                    border.width: customColor.visualFocus ? 2 : 0
                                }
                                onClicked: picker.open()
                            }
                        }
                        Rectangle { x:14;y:49;width:parent.width-28;height:1;color:win.divider }
                        Text { x:14;y:61;text: I18n.tr("Follow wallpaper colors");color:win.ink;font.family: Theme.font;font.pixelSize:12 }
                        SettingsControls.Toggle {
                            anchors.right: parent.right; anchors.rightMargin: 15; y: 56
                            checked: Config.value(win.scope, "accentSource") === "wallpaper"
                            palette.highlight: Theme.materialAccent(Config.effective(win.scope))
                            Accessible.name: I18n.tr("Follow wallpaper colors")
                            onToggled: win.save("accentSource", checked ? "wallpaper" : "custom")
                        }
                    }
                }
                Loader {
                    width: parent.width
                    active: win.page === 11
                    visible: active
                    sourceComponent: PreviewGroup { settingsWindow: win; objectName: "notification-previews"; settingKey: "notifStyle"; preview: notificationPreview; previewHeight: 110; previewWidth: 300 }
                }
                Loader {
                    width: parent.width
                    active: win.page === 1
                    visible: active
                    sourceComponent: PreviewGroup { settingsWindow: win; objectName: "activity-clock-previews"; settingKey: "activityClock"; preview: activityPreview; previewHeight: 88; previewWidth: 280 }
                }
                Loader {
                    width: parent.width
                    active: win.page === 0
                    visible: active
                    sourceComponent: PreviewGroup { settingsWindow: win; objectName: "motion-previews"; settingKey: "motion"; preview: motionPreview; previewHeight: 104; previewWidth: 310 }
                }
                Loader {
                    width: parent.width
                    active: win.page === 2
                    visible: active
                    sourceComponent: SpotlightPositionPreview { objectName: "spotlight-position-preview" }
                }
                Rectangle {
                    visible: win.page === 12; width: parent.width; height: 54; radius: 8; color: win.group
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                        Label { font.family: Theme.font; text: I18n.tr("Volume"); color: win.ink }
                        SettingsControls.Range {
                            Layout.fillWidth: true
                            Accessible.name: I18n.tr("Volume")
                            enabled: !!Hub.sink?.audio
                            value: Hub.volume
                            onMoved: Hub.setVolume(value)
                        }
                        SettingsControls.Toggle {
                            text: I18n.tr("Mute")
                            enabled: !!Hub.sink?.audio
                            checked: Hub.muted
                            onToggled: Hub.toggleMute()
                        }
                    }
                }
                Loader {
                    active: win.page === 10
                    visible: active; width: parent.width
                    sourceComponent: Column {
                        spacing: 10
                        Text { font.family: Theme.font; text: I18n.tr("Keyboard"); color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Adapters.HyprlandInputSettings { id: keyboard; width: parent.width; keyboard: true; ink: win.ink }
                        Text { font.family: Theme.font; visible: keyboard.available; text: I18n.tr("Mouse"); color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Adapters.HyprlandInputSettings { visible: keyboard.available; width: parent.width; showStatus: false; ink: win.ink }
                    }
                }
                Column { visible: win.preferenceRows.length > 0; width: parent.width; spacing: 4
                    Item { width:parent.width;height:28
                        Text { text: I18n.tr(win.page===1?"Island & glass":win.page===2?"Palette & motion":win.page===3?"Lockscreen":win.page===11?"Notifications":win.page===12?"Notification sound":"Preferences");color:win.ink;font.family: Theme.font;font.pixelSize:14;font.weight:Font.DemiBold;leftPadding:14 }
                        Text { visible:win.scope!=="general";anchors.right:parent.right;anchors.rightMargin:14;text: I18n.tr("Use General");color:win.accent;font.family: Theme.font;font.pixelSize:12;MouseArea{anchors.fill:parent;onClicked: win.scope === "island" && Theme.obsidian
                            ? Config.inheritKeys(win.scope, Object.keys(Config.island).filter(key => key !== "style"))
                            : Config.inherit(win.scope)} }
                    }
                    Rectangle {
                        width: parent.width; height: preferenceRows.implicitHeight
                        radius: 12; color: win.group
                        Column {
                            id: preferenceRows
                            width: parent.width
                            Repeater {
                                model: win.preferenceRows
                                FormRow {
                                    required property string modelData
                                    required property int index
                                    settingKey: modelData
                                    grouped: true
                                    Rectangle {
                                        visible: parent.index > 0
                                        x: 14; width: parent.width - 28; height: 1; color: win.divider
                                    }
                                }
                            }
                        }
                    }
                    
                }
                Column {
                    visible: win.page === 11; width: parent.width; spacing: 4
                    Text { text: I18n.tr("Focus"); color: win.ink; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold; leftPadding: 14; bottomPadding: 6 }
                    FocusSettings { width: parent.width }
                    Repeater { model: win.focusKeys; FormRow { required property string modelData; settingKey: modelData } }
                }
                Loader {
                    active: win.page === 2
                    visible: active
                    width: parent.width
                    sourceComponent: SpotlightQuickKeys {}
                }
                Column { visible:win.page===5;width:parent.width;spacing:10
                    SettingsControls.Field { width: parent.width; placeholderText: I18n.tr("Find shortcuts"); onTextChanged: win.shortcutSearch = text }
                    Text { font.family: Theme.font; visible: !win.bindings.length; text: I18n.tr("No system shortcuts available."); color: win.secondary }
                    Repeater { model:win.filteredBindings
                        Row { required property var modelData;width:parent.width;height:34
                            Text { width:parent.width*.65;text: win.shortcutLabel(modelData.label);color:win.ink;font.family: Theme.font;font.pixelSize:13;elide:Text.ElideRight }
                            Text { text: I18n.tr(modelData.combo||modelData.chord||"Unassigned");color:win.secondary;font.family: Theme.font;font.pixelSize:12 }
                        }
                    }
                    Text { width:parent.width;wrapMode:Text.WrapAnywhere;color:win.secondary;font.family: Theme.font;font.pixelSize:12;text: I18n.tr("Tahoe IPC\nqs -c shell ipc call tahoe launcher\nqs -c shell ipc call tahoe settings\nqs -c shell ipc call tahoeIsland toggle\nqs -c shell ipc call tahoeIsland center\nqs -c shell ipc call tahoeIsland playPause\nqs -c shell ipc call tahoeIsland next\nqs -c shell ipc call tahoeIsland previous\nqs -c shell ipc call tahoeIsland dnd\nqs -c shell ipc call tahoeIsland timer 300{ryokuCommands}\n\nPalette: arrows · Enter · Tab · Esc\nIsland: click · right-click · middle-click · scroll · 1–4 · Esc", {ryokuCommands: win.ryokuSession ? "\nryoku-shell lock\nryoku-shell suspend" : ""})}
                }
                Text { visible: win.preferenceRows.length > 0 || win.inputPage; width:parent.width;wrapMode:Text.WordWrap;text: I18n.tr(win.scope==="general"?"Changes apply across Tahow.":"These preferences override General for this component.");color:win.secondary;font.family: Theme.font;font.pixelSize:11;leftPadding:14;bottomPadding:14 }
            }
        }
    }
}
