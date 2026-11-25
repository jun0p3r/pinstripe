import QtQuick
import QtQuick.Effects

// Aqua-style indeterminate progress bar: square glossy bar with blue diagonal
// stripes scrolling through it.
Item {
    id: pole

    property bool running: visible
    property int period: 700          // ms for one stripe to scroll past

    implicitHeight: 13
    implicitWidth: 200

    // one seamless stripe tile: light blue ground, a darker 45° band
    readonly property string tile: "data:image/svg+xml;utf8,"
        + "<svg xmlns='http://www.w3.org/2000/svg' width='40' height='24' viewBox='0 0 40 24'>"
        + "<rect width='40' height='24' fill='%23dfeafa'/>"
        + "<polygon points='0,24 14,0 34,0 20,24' fill='%232a72dc'/>"
        + "</svg>"

    Item {
        id: bar
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Image {
            id: stripes
            readonly property real tileW: Math.round(parent.height * 40 / 24)
            width: parent.width + tileW
            height: parent.height
            source: pole.tile
            sourceSize: Qt.size(tileW, parent.height)
            fillMode: Image.Tile
            smooth: true

            NumberAnimation on x {
                running: pole.running
                from: -stripes.tileW
                to: 0
                duration: pole.period
                loops: Animation.Infinite
            }
        }

        // ---- Aqua glass over the stripes ----
        // deeper tone through the lower middle, like a filled glass tube
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.00; color: Qt.rgba(0, 0.12, 0.45, 0.00) }
                GradientStop { position: 0.50; color: Qt.rgba(0, 0.12, 0.45, 0.00) }
                GradientStop { position: 0.52; color: Qt.rgba(0, 0.12, 0.45, 0.22) }
                GradientStop { position: 0.80; color: Qt.rgba(0, 0.12, 0.45, 0.06) }
                GradientStop { position: 1.00; color: Qt.rgba(0, 0.12, 0.45, 0.00) }
            }
        }
        // specular highlight: bright top half with a crisp lower edge
        Rectangle {
            x: 1
            y: 1
            width: parent.width - 2
            height: Math.round(parent.height * 0.48)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.95) }
                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.62) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.40) }
            }
        }
        // light pooling along the bottom
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            height: Math.round(parent.height * 0.38)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(0.75, 0.9, 1, 0.0) }
                GradientStop { position: 1; color: Qt.rgba(0.85, 0.95, 1, 0.55) }
            }
        }
        // inner shadow along the top edge
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Qt.rgba(0, 0, 0, 0.28)
        }
    }

    Item {
        id: capsuleMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: 0; antialiasing: true }
    }

    MultiEffect {
        anchors.fill: parent
        source: bar
        maskEnabled: true
        maskSource: capsuleMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: "transparent"
        border.width: 1
        border.color: "#6a7686"
        antialiasing: true
    }
}
