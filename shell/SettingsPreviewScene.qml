import QtQuick

Item {
    id: root
    default property alias sceneContent: scene.data
    property int desktopWidth: 960
    property int desktopHeight: 540
    property url wallpaperSource: Theme.wallpaperUrl(Theme.wallpaper)
    property color backgroundColor: "#233e53"
    property bool sampleWallpaper: false
    readonly property var wallpaperTexture: sampleWallpaper ? backdrop : null

    function sampleRect(item) {
        const origin = item.mapToItem(wallpaper, 0, 0);
        const corner = item.mapToItem(wallpaper, item.width, item.height);
        return Qt.rect(origin.x / wallpaper.width, origin.y / wallpaper.height,
            (corner.x - origin.x) / wallpaper.width, (corner.y - origin.y) / wallpaper.height);
    }

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: root.backgroundColor
        clip: true
        Item {
            id: wallpaper
            anchors.fill: parent
            Rectangle { anchors.fill: parent; color: root.backgroundColor }
            Image {
                anchors.fill: parent
                source: root.wallpaperSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 480
            }
        }
        ShaderEffectSource {
            id: backdrop
            sourceItem: root.sampleWallpaper ? wallpaper : null
            visible: false
        }
        Item {
            id: scene
            width: root.desktopWidth
            height: root.desktopHeight
            anchors.centerIn: parent
            transformOrigin: Item.Center
            scale: Math.min(root.width / width, root.height / height)
        }
    }
}
