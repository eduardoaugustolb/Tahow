import QtQuick
import "lib/material.js" as Material
import QtQuick.Window
import QtQuick.Effects
import QtQuick.Shapes
Item {
    id: root
    property var options: Config.island
    property bool followShellStyle: true
    readonly property bool obsidian: options.style === "obsidian" || (followShellStyle && Theme.obsidian)
    readonly property bool glassEnabled: !obsidian && options.style !== "black" && !Host.gameSessionActive
    readonly property bool backdropEnabled: refraction && (glassEnabled || (obsidian && !Host.gameSessionActive))
    readonly property color accent: options === Config.island ? Theme.accent : Theme.materialAccent(options)
    readonly property real tintOpacity: Material.opacity(options.glassOpacity)
    property string compositorTarget: "quickshell:island"
    property bool useCompositor: true
    property bool compositorWithoutCapture: false
    readonly property bool compositorAvailable: compositor.materialAvailable
    property bool refraction: true
    readonly property bool prismatic: !obsidian && options.style === "prism"
    readonly property real refractionAmount: Material.glassRefraction(prismatic)
    readonly property real innerShadow: Material.glassInnerShadow(options.innerShadow)
    readonly property real bezel: Material.glassBezel(options.bezel)
    property real radius: 20
    property color tint: Theme.glassTint
    property bool rim: root.refraction && root.options.glassRim && root.glassEnabled
    property bool sheen: Theme.glass
    property bool shadow: true
    property real shadowBlur: 30
    property real shadowY: 10
    property color glowColor: Theme.accent
    property real glowStrength: 0
    readonly property real r: Math.max(0, Math.min(radius, height / 2, width / 2))
    property var texture: Host.backdrops[Screen.name] || null
    property rect textureRect: {
        let ancestor = root;
        while (ancestor) { ancestor.x; ancestor.y; ancestor.width; ancestor.height; ancestor.scale; ancestor = ancestor.parent; }
        if (root.Window.window) { root.Window.window.x; root.Window.window.y; }
        const p = root.mapToGlobal(0, 0);
        return Qt.rect((p.x - Screen.virtualX) / Math.max(1, Screen.width), (p.y - Screen.virtualY) / Math.max(1, Screen.height), root.width / Math.max(1, Screen.width), root.height / Math.max(1, Screen.height));
    }
    property bool sampledFrame: false
    onTextureChanged: sampledFrame = false
    onRefractionChanged: sampledFrame = false
    // QSB shaders can retain Uncompiled with a cached RHI pipeline. Wait for
    // an actual submitted frame instead of using Compiled as a readiness gate.
    readonly property bool compositorReady: compositor.ready
    // A fully clipped consumer needs no texture; unsupported transforms still
    // require their QML fallback even when the primary island is already native.
    readonly property bool snapshotFallbackNeeded: root.backdropEnabled && root.options.screenCapture && !compositorReady
        && (!compositor.geometry.supported || (compositor.geometry.clipWidth > 0 && compositor.geometry.clipHeight > 0))
    readonly property bool liquidReady: compositor.ready || (glass.visible && sampledFrame && glass.status !== ShaderEffect.Error)
    function materialState() { return {provider: compositor.ready ? "compositor-live" : root.texture !== null ? "snapshot" : "simulated", compositorAvailable: compositor.available, compositorReady: compositor.ready, screen: Screen.name, textureReady: texture !== null, shaderVisible: glass.visible, shaderStatus: glass.status, shaderLog: glass.log, themeGlass: root.glassEnabled}; }
    property real liquidMix: liquidReady ? 1 : 0
    Behavior on liquidMix { NumberAnimation { duration: root.options.motion === "reduced" ? 1 : 150; easing.type: Easing.InOutQuad } }
    Connections {
        target: root.Window.window
        enabled: glass.visible && !root.sampledFrame
        function onFrameSwapped() { root.sampledFrame = true; }
    }
    RectangularShadow { anchors.fill: parent; visible: root.shadow; radius: root.r; blur: root.shadowBlur; offset.y: root.shadowY; color: root.obsidian ? "#42060913" : Theme.shadow }
    Rectangle {
        anchors.fill: parent; radius: root.r
        visible: !root.obsidian
        opacity: 1 - root.liquidMix
        gradient: Gradient {
            GradientStop { position: 0; color: root.refraction ? Theme.alpha(root.glassEnabled ? Theme.mix(root.tint, Qt.rgba(1,1,1,1), Theme.dark ? 0.09 : 0.38) : root.tint, root.glassEnabled ? Math.min(1, root.tintOpacity + 0.08) : 1) : Theme.alpha(Theme.mix(root.tint,Qt.rgba(1,1,1,1),Theme.dark ? 0.22 : 0.44),0.64) }
            GradientStop { position: 0.48; color: root.refraction ? Theme.alpha(root.tint,root.glassEnabled ? root.tintOpacity : 1) : Theme.alpha(Theme.mix(root.tint,root.accent,0.08),0.48) }
            GradientStop { position: 1; color: root.refraction ? Theme.alpha(root.tint,root.glassEnabled ? root.tintOpacity : 1) : Theme.alpha(Theme.mix(root.tint,Qt.rgba(1,1,1,1),Theme.dark ? 0.10 : 0.3),0.58) }
        }
        border.width: root.glassEnabled && !root.refraction ? 1 : 0
        border.color: Qt.rgba(1, 1, 1, Theme.dark ? 0.26 : 0.54)
    }
    Rectangle { anchors.fill: parent; anchors.margins: 1.5; radius: Math.max(0,root.r-1.5); color: "transparent"; visible: !root.obsidian && !root.refraction; border.width: 0.5; border.color: Qt.rgba(1,1,1,Theme.dark ? 0.08 : 0.34) }
    CompositorGlass {
        id: compositor
        anchors.fill: parent
        target: root.compositorTarget
        discoverWhileHidden: target === "tahow-settings" || target === "launcher-noblur" || target === "quickshell:tahow-input"
        active: root.useCompositor && root.backdropEnabled && (root.obsidian || root.compositorWithoutCapture || root.options.screenCapture)
        radius: root.r
        prism: root.prismatic
        bezel: root.bezel; thickness: root.obsidian ? 0 : root.options.thickness * root.refractionAmount
        ior: root.options.ior; dispersion: root.obsidian ? 0 : root.options.dispersion; frost: root.obsidian ? 24 : root.options.frost
        innerShadow: root.obsidian ? 0 : root.innerShadow
        rim: root.rim ? root.options.rimStrength : 0
    }
    NativeGlass {
        id: glass
        objectName: "glass-preview-optics"
        anchors.fill: parent; visible: root.backdropEnabled && root.options.screenCapture && root.texture !== null && !compositor.ready
        // Keep one nearly transparent draw while the shader is prepared. The
        // fallback stays underneath until the replacement is ready to blend in.
        opacity: Math.max(0.01, root.liquidMix)
        src: root.texture
        sourceRect: root.textureRect

        topLeftRadius: root.r; topRightRadius: root.r; bottomLeftRadius: root.r; bottomRightRadius: root.r
        tintColor: root.tint; tintAmount: 0 // The shared veil below applies configured opacity once.
        prism: root.prismatic ? 1 : 0
        bezel: root.bezel
        thickness: root.obsidian ? 0 : root.options.thickness * root.refractionAmount
        ior: root.options.ior; dispersion: root.obsidian ? 0 : root.options.dispersion * root.refractionAmount
        frost: root.obsidian ? 8 : Math.max(0, root.options.frost / 5); rim: root.rim ? root.options.rimStrength : 0
        innerShadow: root.obsidian ? 0 : root.innerShadow
        saturation: root.obsidian ? 0.45 : 1.25
    }
    Rectangle {
        objectName: "glass-preview-veil"
        anchors.fill: parent
        radius: root.r
        visible: !root.obsidian && (glass.visible || compositor.ready)
        color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 1); opacity: root.tintOpacity * root.liquidMix
    }
    Loader {
        anchors.fill: parent
        active: root.obsidian
        sourceComponent: Rectangle {
            radius: root.r
            color: "transparent"
            border.width: 1
            border.color: "#88e2e3ea"
            Shape {
                id: reflection
                anchors.fill: parent
                anchors.margins: 1
                ShapePath {
                    strokeWidth: -1
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0
                        x2: reflection.width; y2: reflection.height
                        GradientStop { position: 0; color: "#b326272c" }
                        GradientStop { position: 0.23; color: "#bb09090b" }
                        GradientStop { position: 0.55; color: "#b9030305" }
                        GradientStop { position: 0.78; color: "#bb08090c" }
                        GradientStop { position: 1; color: "#b62b2c31" }
                    }
                    PathRectangle {
                        width: reflection.width
                        height: reflection.height
                        radius: Math.max(0, root.r - 1)
                    }
                }
            }
        }
    }
}
