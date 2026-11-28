import QtQuick
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import "i18n"
import "i18n/material.js" as Material

Rectangle {
    id: root
    width: Screen.width
    height: Screen.height
    color: "#377b9d"
    readonly property real s: Math.min(width / 1512, height / 982)
    readonly property bool inSession: typeof sddm !== "undefined" && typeof sddm.fingerprintState !== "undefined"
    readonly property var live: liveLoader.item
    readonly property bool darkMaterial: root.live ? root.live.dark : true
    readonly property color materialTint: root.live ? root.live.materialTint : Material.base(darkMaterial)
    property date now: new Date()
    property bool expanded: !inSession
    property bool submitting: false
    property real unlockProgress: 0
    // Same motion table as the installed Dynamic Island Theme.qml.
    readonly property string motionMode: live ? live.motion : "balanced"
    function duration(ms) { return reducedMotion ? 1 : Math.round(ms * (live ? live.mediumDuration : 300) / 300); }
    readonly property bool reducedMotion: motionMode === "reduced"
    readonly property real islandSpring: ({gentle: 3.0, balanced: 3.6, bouncy: 4.2, reduced: 7})[motionMode] || 3.6
    readonly property real islandDamping: ({gentle: 0.42, balanced: 0.30, bouncy: 0.21, reduced: 1.0})[motionMode] || 0.30
    property bool revealed: false
    property real fieldHeight: expanded ? 32 * s : 0
    Behavior on fieldHeight {
        enabled: !root.reducedMotion
        SpringAnimation { spring: root.islandSpring * 1.12; damping: Math.min(1, root.islandDamping + 0.06); epsilon: 0.25 }
    }
    property string errorMessage: ""
    readonly property int sessionIndex: typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    readonly property string loginUser: (typeof userModel !== "undefined" ? userModel.lastUser : "")
        || userHelper.currentItem?.accountName
        || (typeof config !== "undefined" ? String(config.loginUser || "") : "")
    readonly property bool fingerprintReady: inSession && sddm.fingerprintReady
    readonly property string displayName: userHelper.currentItem ? userHelper.currentItem.displayName : loginUser
    readonly property string avatarUrl: userHelper.currentItem ? userHelper.currentItem.avatarUrl : ""
    readonly property bool clock24h: live ? live.use24h : typeof config !== "undefined" && String(config.clock24h) === "true"

    function submit() {
        if (submitting || !password.text.length || !loginUser.length) return
        errorMessage = ""
        submitting = true
        sddm.login(loginUser, password.text, sessionIndex)
    }
    Loader { id: liveLoader; active: root.inSession; source: "LiveData.qml" }
    ListView {
        id: userHelper
        visible: false; width: 1; height: 1
        model: typeof userModel !== "undefined" ? userModel : null
        currentIndex: typeof userModel !== "undefined" ? Math.max(0, userModel.lastIndex) : 0
        delegate: Item {
            required property var model
            property string accountName: model.name || ""
            property string displayName: model.realName || accountName || root.loginUser
            property string avatarUrl: model.icon || ""
        }
    }
    Timer { interval: 1000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }
    Component.onCompleted: { password.forceActiveFocus(); revealed = true }
    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        function onLoginFailed() {
            unlockAnimation.stop()
            root.unlockProgress = 0
            root.submitting = false
            root.expanded = true
            root.errorMessage = I18n.tr("Login Failed")
            password.clear()
            password.forceActiveFocus()
            shake.restart()
        }
        function onLoginSucceeded() {
            password.clear()
            unlockAnimation.restart()
        }
    }

    // The wallpaper belongs to the desktop, not the theme. No Apple assets.
    Item {
        id: background
        anchors.fill: parent
        Rectangle { anchors.fill: parent; color: root.color }
        Image {
            id: wallpaper
            anchors.fill: parent
            source: root.live ? root.live.wallpaperUrl : (typeof config !== "undefined" ? String(config.background || "") : "")
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
        }
    }
    ShaderEffectSource {
        id: wallpaperTexture; sourceItem: background; hideSource: false
        live: root.visible; visible: false
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#100b1b24" }
            GradientStop { position: 0.6; color: "#000b1b24" }
            GradientStop { position: 1; color: "#380b1b24" }
        }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: { root.expanded = true; password.forceActiveFocus() }
    }
    Column {
        id: clockGroup
        property real entranceOpacity: root.revealed ? 1 : 0
        opacity: entranceOpacity * (1 - root.unlockProgress)
        scale: root.revealed ? 1 : 0.92
        Behavior on entranceOpacity {
            SequentialAnimation {
                PauseAnimation { duration: root.revealed && !root.reducedMotion ? 70 : 0 }
                NumberAnimation { duration: root.reducedMotion ? 1 : (root.revealed ? 280 : 150); easing.type: root.live ? root.live.easing : Easing.OutCubic }
            }
        }
        Behavior on scale { NumberAnimation { duration: root.reducedMotion ? 1 : 460; easing.type: root.live ? root.live.easing : Easing.OutCubic; easing.overshoot: 1.3 } }
        transform: Translate { y: -36 * root.s * root.unlockProgress }
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.088
        spacing: -9 * root.s
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr(I18n.locale.toString(root.now, "ddd MMM d"))
            color: "#c4efff"; font.family: root.live ? root.live.fontFamily : "Inter"; font.weight: Font.DemiBold
            font.pixelSize: 27 * root.s
        }
        GlassClock {
            anchors.horizontalCenter: parent.horizontalCenter
            s: root.s
            backdrop: wallpaperTexture
            scene: root
            options: key => root.live?.option(key)
            tint: root.materialTint
            fontFamily: root.live ? root.live.fontFamily : "Inter"
            text: Qt.formatTime(root.now, root.clock24h ? "HH:mm" : "h:mm")
        }
    }
    Row {
        anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 16 * root.s; spacing: 14 * root.s
        Text {
            text: I18n.tr(typeof keyboard !== "undefined" && keyboard.capsLock ? "⇪" : "")
            color: "white"; font.pixelSize: 13 * root.s
        }
        Text {
            visible: root.live && root.live.batteryLevel >= 0
            text: I18n.tr(root.live ? (root.live.charging ? "ϟ  " : "") + root.live.batteryLevel + "%" : "")
            color: "#e6f4fa"; font.family: root.live ? root.live.fontFamily : "Inter"; font.pixelSize: 12 * root.s
        }
    }
    Column {
        id: profile
        transformOrigin: Item.Bottom
        scale: Math.max(1,Math.min(1.4,root.live ? root.live.option("lockFooterScale") : 1.12))
        opacity: 1 - root.unlockProgress
        transform: Translate { y: 22 * root.s * root.unlockProgress }
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.84 - (root.expanded ? 35 * root.s : 0)
        width: 300 * root.s; spacing: 11 * root.s
        Behavior on y {
            enabled: !root.reducedMotion
            SpringAnimation { spring: root.islandSpring; damping: root.islandDamping; epsilon: 0.25 }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 50 * root.s; height: width; radius: width / 2
            color: "#9af4bc"
            Text {
                anchors.centerIn: parent
                visible: !avatar.visible
                text: I18n.tr(root.displayName.slice(0, 1).toUpperCase())
                font.family: root.live ? root.live.fontFamily : "Inter"; font.pixelSize: 22 * root.s; font.weight: Font.Medium
                color: "#275442"
            }
            Image {
                id: avatar; anchors.fill: parent; source: root.avatarUrl
                visible: status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                layer.enabled: true
                layer.effect: OpacityMask { maskSource: Rectangle { width: avatar.width; height: avatar.height; radius: width / 2 } }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr(root.displayName)
            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            color: "white"; font.family: root.live ? root.live.fontFamily : "Inter"; font.pixelSize: 14 * root.s; font.weight: Font.DemiBold
            style: Text.Raised; styleColor: "#33000000"
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 188 * root.s; height: Math.max(0, root.fieldHeight)
            visible: height > 0; clip: true; radius: 18 * root.s
            color: root.darkMaterial ? "#30101318" : "#18ffffff"; border.color: password.activeFocus && root.live ? Qt.rgba(root.live.accent.r,root.live.accent.g,root.live.accent.b,0.48) : "#30ffffff"
            opacity: root.expanded ? 1 : 0
            scale: root.expanded ? 1 : 0.92
            Behavior on opacity { NumberAnimation { duration: root.reducedMotion ? 1 : (root.expanded ? 280 : 150); easing.type: root.live ? root.live.easing : Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: root.reducedMotion ? 1 : 460; easing.type: root.live ? root.live.easing : Easing.OutCubic; easing.overshoot: 1.3 } }
            LiquidGlass {
                anchors.fill: parent
                src: wallpaperTexture
                topLeftRadius: parent.radius; topRightRadius: parent.radius
                bottomLeftRadius: parent.radius; bottomRightRadius: parent.radius
                tintColor: root.materialTint
                tintAmount: Material.amount(root.live ? root.live.option("lockTint") : 0.035, 0.035); frost: 1.5; rim: root.live ? root.live.option("lockRim") : 0.22
                ior: root.live ? root.live.option("lockIor") : 1.25; thickness: (root.live ? root.live.option("lockThickness") : 14) * root.s * (root.live && root.live.option("style") === "prism" ? 2 : 1) * Material.glassRefraction(prism > 0.5)
                bezel: Material.glassBezel(root.live ? root.live.option("lockBezel") : 6) * root.s * (root.live && root.live.option("style") === "prism" ? 1.5 : 1)
                innerShadow: Material.glassInnerShadow(1)
                prism: root.live && root.live.option("style") === "prism" ? 1 : 0
                dispersion: root.live && root.live.option("style") === "prism" ? Math.max(0.16, root.live.option("lockDispersion") * 2) : root.live ? root.live.option("lockDispersion") : 0.08; energy: root.live ? root.live.option("lockEnergy") : 0.05
                sourceRect: {
                    const point = mapToItem(root, 0, 0)
                    return Qt.rect(point.x / root.width, point.y / root.height, width / root.width, height / root.height)
                }
            }
            TextInput {
                id: password; anchors.fill: parent
                objectName: "passwordInput"
                anchors.leftMargin: 13 * root.s; anchors.rightMargin: 34 * root.s
                verticalAlignment: TextInput.AlignVCenter
                color: "white"; font.family: root.live ? root.live.fontFamily : "Inter"; font.pixelSize: 13 * root.s
                echoMode: TextInput.Password; passwordCharacter: "•"; selectByMouse: true
                enabled: !root.submitting; focus: true
                onTextChanged: if (text.length) root.expanded = true
                onAccepted: root.submit()
                Keys.onEscapePressed: { clear(); root.expanded = false; root.errorMessage = "" }
            }
            Text {
                anchors.left: parent.left; anchors.leftMargin: 13 * root.s; anchors.verticalCenter: parent.verticalCenter
                visible: !password.text.length; text: I18n.tr("Password")
                color: "#ddffffff"; font.family: root.live ? root.live.fontFamily : "Inter"; font.pixelSize: 12 * root.s
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 9 * root.s; anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr(root.submitting ? "…" : "➜"); color: "white"; font.pixelSize: 18 * root.s
                MouseArea { anchors.fill: parent; anchors.margins: -6 * root.s; onClicked: root.submit() }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr(root.errorMessage || (root.fingerprintReady ? I18n.tr("Touch sensor or enter password") : I18n.tr("Enter Password")))
            color: root.errorMessage ? "#ffd2cc" : "#e3f2f6"
            font.family: root.live ? root.live.fontFamily : "Inter"; font.pixelSize: 11 * root.s
        }
    }
    // Current qylock closes non-clockwork themes 100 ms after authentication.
    // Finish within that host-owned interval; never delay or fake PAM success.
    NumberAnimation {
        id: unlockAnimation; target: root; property: "unlockProgress"
        from: 0; to: 1; duration: root.reducedMotion ? 1 : 90; easing.type: root.live ? root.live.easing : Easing.OutCubic
    }
    SequentialAnimation {
        id: shake
        NumberAnimation { target: profile; property: "anchors.horizontalCenterOffset"; to: -8 * root.s; duration: root.duration(55) }
        NumberAnimation { target: profile; property: "anchors.horizontalCenterOffset"; to: 8 * root.s; duration: root.duration(80) }
        NumberAnimation { target: profile; property: "anchors.horizontalCenterOffset"; to: 0; duration: root.duration(55) }
    }
}
