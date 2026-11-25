import QtQuick

// Small Aqua pop-up button ("Session: Plasma ⌄") with a white drop-down menu.
Item {
    id: popup

    property QtObject theme
    property string label: ""
    property var items: []          // array of strings
    property int currentIndex: 0
    property bool open: false
    signal activated(int index)

    readonly property real s: theme.s
    readonly property real widestItem: {
        var w = 0;
        for (var i = 0; i < items.length; i++) w = Math.max(w, metrics.advanceWidth(items[i]));
        return w;
    }

    FontMetrics {
        id: metrics
        font.family: popup.theme.textFamily
        font.pixelSize: Math.round(12 * popup.s)
    }

    width: row.width
    height: Math.round(20 * s)

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.round(5 * popup.s)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: popup.label
            color: "#4a4a4a"
            font.family: popup.theme.textFamily
            font.pixelSize: Math.round(12 * popup.s)
        }

        Rectangle {
            id: chip
            anchors.verticalCenter: parent.verticalCenter
            width: chipText.implicitWidth + cap.width + Math.round(16 * popup.s)
            height: Math.round(19 * popup.s)
            radius: Math.round(4 * popup.s)
            border.width: 1
            border.color: "#8d8d8d"
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0.00; color: "#ffffff" }
                GradientStop { position: 0.49; color: "#ececec" }
                GradientStop { position: 0.51; color: "#e0e0e0" }
                GradientStop { position: 1.00; color: "#f8f8f8" }
            }

            Rectangle {
                x: Math.round(3 * popup.s); y: 1
                width: parent.width - 2 * x
                height: Math.round(parent.height * 0.46)
                radius: Math.round(3 * popup.s)
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.8) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.1) }
                }
            }

            Text {
                id: chipText
                anchors.left: parent.left
                anchors.leftMargin: Math.round(7 * popup.s)
                anchors.verticalCenter: parent.verticalCenter
                text: popup.items.length > popup.currentIndex && popup.currentIndex >= 0 ? popup.items[popup.currentIndex] : ""
                color: "#111111"
                font.family: popup.theme.textFamily
                font.pixelSize: Math.round(12 * popup.s)
            }

            // blue "arrows" cap on the right, like classic pop-up menus
            Rectangle {
                id: cap
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 1
                width: Math.round(16 * popup.s)
                radius: Math.round(3 * popup.s)
                gradient: Gradient {
                    GradientStop { position: 0.00; color: "#8ec2f5" }
                    GradientStop { position: 0.49; color: "#3d8ae8" }
                    GradientStop { position: 0.51; color: "#1f6bd8" }
                    GradientStop { position: 1.00; color: "#8fd0ff" }
                }
                Image {
                    anchors.centerIn: parent
                    width: Math.round(10 * popup.s)
                    height: width
                    sourceSize: Qt.size(width * 2, height * 2)
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='white' stroke-width='3' stroke-linecap='round' stroke-linejoin='round'><path d='M7 9l5-5 5 5M7 15l5 5 5-5'/></svg>"
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: popup.open = !popup.open
            }
        }
    }

    // drop-down menu
    Rectangle {
        id: menu
        visible: popup.open
        z: 100
        x: chip.x
        y: popup.height + Math.round(2 * popup.s)
        width: Math.max(chip.width, popup.widestItem + Math.round(40 * popup.s))
        height: list.height + Math.round(8 * popup.s)
        color: Qt.rgba(1, 1, 1, 0.97)
        border.width: 1
        border.color: "#a0a0a0"
        radius: Math.round(3 * popup.s)

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: Math.round(3 * popup.s)
            anchors.bottomMargin: -Math.round(3 * popup.s)
            z: -1
            radius: parent.radius
            color: Qt.rgba(0, 0, 0, 0.18)
        }

        Column {
            id: list
            x: 1
            y: Math.round(4 * popup.s)
            width: menu.width - 2

            Repeater {
                model: popup.items
                delegate: Rectangle {
                    id: entry
                    required property string modelData
                    required property int index
                    width: list.width
                    height: Math.round(20 * popup.s)
                    color: "transparent"
                    gradient: hover.containsMouse ? sel : null
                    Gradient {
                        id: sel
                        GradientStop { position: 0; color: "#5f9be8" }
                        GradientStop { position: 1; color: "#2a6fd6" }
                    }
                    Text {
                        x: Math.round(8 * popup.s)
                        anchors.verticalCenter: parent.verticalCenter
                        text: (entry.index === popup.currentIndex ? "✓ " : "    ") + entry.modelData
                        color: hover.containsMouse ? "white" : "#111111"
                        font.family: popup.theme.textFamily
                        font.pixelSize: Math.round(12 * popup.s)
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { popup.open = false; popup.activated(entry.index) }
                    }
                }
            }
        }
    }
}
