// Pinstripe splash — continues the Pinstripe login screen.
// It opens on the same background (so the greeter → splash switch is
// invisible), zooms a "Welcome" card in, then zooms it out as Plasma
// finishes starting.
import QtQuick
import QtQuick.Effects

Rectangle {
    id: root
    color: "#6f9fd8"

    // set by ksplash as startup progresses (Plasma uses 1…6)
    property int stage

    readonly property real s: Math.min(width / 1920, height / 1080)
    function px(v) { return Math.round(v * s) }

    readonly property string status: stage >= 5 ? qsTr("Ready")
                                   : stage >= 4 ? qsTr("Starting applications…")
                                   : stage >= 3 ? qsTr("Loading desktop…")
                                   : qsTr("Starting Plasma…")

    onStageChanged: if (stage >= 5) outro.start()

    FontLoader { id: textFont; source: "fonts/DejaVuSans.ttf" }
    FontLoader { id: titleFont; source: "fonts/EBGaramond12-Regular.otf" }

    // Same picture as the login screen: pinstripe-splash-sync copies the login
    // background here as wallpaper.jpg; until then, the theme's default.
    Image {
        id: synced
        visible: false
        source: "images/wallpaper.jpg"
        sourceSize: Qt.size(8, 8)
        asynchronous: false
        cache: false
    }
    Image {
        anchors.fill: parent
        source: synced.status === Image.Ready ? "images/wallpaper.jpg" : "images/water.jpg"
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: true
        smooth: true
    }

    Item {
        id: card
        width: root.px(675)
        height: root.px(370)
        anchors.centerIn: parent
        opacity: 0
        scale: 1.5

        RectangularShadow {
            anchors.fill: parent
            offset.x: 3 * root.s
            offset.y: 8 * root.s
            blur: 30 * root.s
            spread: 0
            color: Qt.rgba(0, 0.04, 0.18, 0.5)
        }

        Rectangle {
            anchors.fill: parent
            color: "#f2f2f2"
            border.width: 1
            border.color: "#a9aeb6"
            clip: true
            Image {
                anchors.fill: parent
                anchors.margins: 1
                source: "images/stripes.png"
                fillMode: Image.Tile
                smooth: false
                sourceSize: Qt.size(4, Math.max(2, Math.round(4 * root.s)))
            }
        }

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.px(40)
            width: root.px(96)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: "images/emblem.png"
            smooth: true
            mipmap: true
        }

        // condensed Garamond title with a soft shadow, as on the login card
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: titleText.implicitWidth * 0.84
            height: titleText.implicitHeight
            y: root.px(190) - titleText.baselineOffset
            Text {
                id: titleText
                visible: false
                text: "Fedora Linux"
                color: "#111111"
                font.family: titleFont.name
                font.pixelSize: root.px(64)
            }
            MultiEffect {
                source: titleText
                width: titleText.implicitWidth
                height: titleText.implicitHeight
                transform: Scale { xScale: 0.84 }
                shadowEnabled: true
                shadowColor: "black"
                shadowOpacity: 0.3
                shadowBlur: 0.45
                shadowVerticalOffset: 3 * root.s
                shadowHorizontalOffset: 1 * root.s
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.px(207)
            text: qsTr("Welcome")
            color: "#a6a6a6"
            font.family: textFont.name
            font.pixelSize: root.px(19)
            font.letterSpacing: 0.8 * root.s
        }

        BarberPole {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.px(268)
            width: root.px(220)
            height: root.px(24)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.px(304)
            text: root.status
            color: "#000000"
            font.family: textFont.name
            font.pixelSize: root.px(15)
        }
    }

    // zoom in, like Breeze's screen transitions
    ParallelAnimation {
        id: intro
        running: true
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 450; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 1.5; to: 1; duration: 500; easing.type: Easing.OutCubic }
    }

    // zoom out as the desktop takes over
    ParallelAnimation {
        id: outro
        NumberAnimation { target: card; property: "opacity"; to: 0; duration: 400; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; to: 0.67; duration: 420; easing.type: Easing.OutCubic }
    }
}
