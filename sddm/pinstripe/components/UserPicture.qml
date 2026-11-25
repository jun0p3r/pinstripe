import QtQuick
import QtQuick.Effects

// Square user picture with slightly rounded corners, a hairline frame and a
// small shadow. Falls back to initials on a grey gradient.
Item {
    id: pic

    property QtObject theme
    property string source
    property string name
    property real size: 48

    width: size
    height: size

    readonly property string resolved: source === "" ? ""
        : (source.indexOf("/") === 0 ? "file://" + source : source)
    readonly property real r: 0

    Rectangle {
        x: 0
        y: Math.max(1, pic.size * 0.03)
        width: pic.size
        height: pic.size
        radius: pic.r
        color: Qt.rgba(0, 0, 0, 0.22)
    }

    Rectangle {
        anchors.fill: parent
        radius: pic.r
        visible: img.status !== Image.Ready
        antialiasing: true
        gradient: Gradient {
            GradientStop { position: 0; color: "#c9ced8" }
            GradientStop { position: 1; color: "#8c93a3" }
        }
        Text {
            anchors.centerIn: parent
            text: {
                var p = pic.name.trim().split(/\s+/);
                var t = p.length && p[0].length ? p[0][0] : "?";
                if (p.length > 1 && p[p.length - 1].length) t += p[p.length - 1][0];
                return t.toUpperCase();
            }
            color: "white"
            font.family: pic.theme ? pic.theme.textFamily : ""
            font.pixelSize: pic.size * 0.38
            font.bold: true
        }
    }

    Image {
        id: img
        anchors.fill: parent
        source: pic.resolved
        sourceSize: Qt.size(pic.size * 2, pic.size * 2)
        fillMode: Image.PreserveAspectCrop
        visible: false
        smooth: true
        mipmap: true
    }

    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: pic.r; antialiasing: true }
    }

    MultiEffect {
        anchors.fill: parent
        source: img
        visible: img.status === Image.Ready
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }

    Rectangle {
        anchors.fill: parent
        radius: pic.r
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.35)
        antialiasing: true
    }
}
