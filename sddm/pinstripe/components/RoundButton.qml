import QtQuick

// Round glossy Aqua button (grey, or blue when `blue`) with a caption underneath (Restart / Shut Down).
Item {
    id: btn

    property QtObject theme
    property string text
    property url icon
    property bool pulse: false
    property bool blue: false       // only Log In is blue, as in OS X
    property real size: 45          // design px
    signal clicked()

    readonly property real s: theme.s
    readonly property real d: Math.round(size * s)

    width: Math.max(d, caption.implicitWidth)
    height: d + Math.round(4 * s) + caption.implicitHeight

    Rectangle {
        id: shadow
        x: ball.x
        y: ball.y + Math.round(1.5 * btn.s)
        width: btn.d
        height: btn.d
        radius: btn.d / 2
        color: Qt.rgba(0, 0, 0, 0.2)
    }

    Rectangle {
        id: ball
        anchors.horizontalCenter: parent.horizontalCenter
        width: btn.d
        height: btn.d
        radius: btn.d / 2
        antialiasing: true
        border.width: 1
        border.color: btn.blue ? "#2c5f9e" : "#7a7a7a"
        gradient: Gradient {
            GradientStop { position: 0.00; color: btn.blue ? (area.pressed ? "#5c95dc" : "#8ec2f5") : (area.pressed ? "#c2c2c2" : "#fdfdfd") }
            GradientStop { position: 0.49; color: btn.blue ? (area.pressed ? "#1d5cbc" : "#3d8ae8") : (area.pressed ? "#a9a9a9" : "#e3e3e3") }
            GradientStop { position: 0.51; color: btn.blue ? (area.pressed ? "#0f4aa8" : "#1f6bd8") : (area.pressed ? "#9c9c9c" : "#d2d2d2") }
            GradientStop { position: 1.00; color: btn.blue ? (area.pressed ? "#5aa0e8" : "#8fd0ff") : (area.pressed ? "#cfcfcf" : "#f8f8f8") }
        }

        SequentialAnimation on opacity {
            running: btn.pulse && btn.visible
            loops: Animation.Infinite
            NumberAnimation { to: 0.72; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
        }

        Rectangle {
            x: Math.round(parent.width * 0.18)
            y: 1
            width: parent.width - 2 * x
            height: Math.round(parent.height * 0.45)
            radius: height / 2
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, btn.blue ? 0.85 : 0.95) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.05) }
            }
        }

        Image {
            anchors.centerIn: parent
            width: Math.round(btn.d * 0.58)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: btn.icon
            opacity: 0.95
        }
    }

    Text {
        id: caption
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: ball.bottom
        anchors.topMargin: Math.round(4 * btn.s)
        text: btn.text
        color: "#1a1a1a"
        style: Text.Raised
        styleColor: "white"
        font.family: btn.theme.textFamily
        font.pixelSize: Math.round(15 * btn.s)
    }

    MouseArea {
        id: area
        anchors.fill: ball
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
