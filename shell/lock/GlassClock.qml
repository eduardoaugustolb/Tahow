import QtQuick

Item {
    id: root
    required property var backdrop
    required property Item scene
    required property string text
    required property var options
    required property color tint
    property string fontFamily: "Inter"
    property real s: 1
    readonly property bool prism: options("style") === "prism"
    readonly property bool optical: GraphicsInfo.api !== GraphicsInfo.Software
    width: glyph.implicitWidth + 8 * s
    height: glyph.implicitHeight + 8 * s
    Text {
        id: glyph
        anchors.centerIn: parent
        text: root.text
        font.family: root.fontFamily; font.weight: Font.DemiBold
        font.pixelSize: 134 * root.s; font.letterSpacing: -7 * root.s
        color: "white"
    }
    ShaderEffectSource {
        id: maskTexture; sourceItem: glyph
        hideSource: root.optical; live: root.visible && root.optical; visible: false
        sourceRect: Qt.rect(-4 * root.s, -4 * root.s, root.width, root.height)
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.optical
        property var backdrop: root.backdrop
        property var glyphs: maskTexture
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector4d sourceRect: {
            const pos = mapToItem(root.scene, 0, 0)
            return Qt.vector4d(pos.x / root.scene.width, pos.y / root.scene.height, width / root.scene.width, height / root.scene.height)
        }
        property color tintColor: root.tint
        property real tintAmount: root.options("style") === "black" ? 1 : (root.options("lockTint") ?? 0.035)
        property real strength: (root.options("lockThickness") ?? 14) * 2 * root.s * (root.prism ? 2 : 1)
        property real ior: root.options("lockIor") ?? 1.25
        property real dispersion: root.prism ? Math.max(0.16, (root.options("lockDispersion") ?? 0.08) * 2) : (root.options("lockDispersion") ?? 0.08)
        property real rim: root.options("lockRim") ?? 0.22
        property real bevel: (root.options("lockBezel") ?? 6) * root.s
        property real energy: root.options("lockEnergy") ?? 0.05
        fragmentShader: Qt.resolvedUrl("shaders/glass_clock.frag.qsb")
    }
}
