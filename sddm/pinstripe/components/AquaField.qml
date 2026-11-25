import QtQuick

// Inset white text field with the soft blue Aqua focus ring.
FocusScope {
    id: field

    property QtObject theme
    property alias text: input.text
    property alias echoMode: input.echoMode
    property alias input: input
    property string placeholder: ""
    property bool showCaps: false
    signal accepted()
    signal edited()

    readonly property real s: theme.s

    implicitWidth: Math.round(240 * s)
    implicitHeight: Math.round(24 * s)

    // focus ring
    Rectangle {
        anchors.fill: parent
        anchors.margins: -Math.round(4 * field.s)
        radius: Math.round(4 * field.s)
        color: "transparent"
        border.width: Math.round(4 * field.s)
        border.color: "#7fb3f2"
        opacity: input.activeFocus ? 0.85 : 0
        antialiasing: true
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    Rectangle {
        id: box
        anchors.fill: parent
        color: "white"
        border.width: 1
        border.color: "#7c7c7c"

        // inner top shadow that makes it look recessed
        Rectangle {
            x: 1; y: 1
            width: parent.width - 2
            height: Math.max(1, Math.round(2 * field.s))
            gradient: Gradient {
                GradientStop { position: 0; color: "#c4c4c4" }
                GradientStop { position: 1; color: "#ffffff" }
            }
        }
    }

    Text {
        anchors.fill: input
        verticalAlignment: Text.AlignVCenter
        visible: input.text === ""
        text: field.placeholder
        color: "#9a9a9a"
        font: input.font
    }

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.right: caps.visible ? caps.left : parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.round(6 * field.s)
        anchors.rightMargin: Math.round(6 * field.s)
        verticalAlignment: TextInput.AlignVCenter
        focus: true
        clip: true
        color: "#111111"
        selectionColor: "#b5d5ff"
        selectedTextColor: "#111111"
        selectByMouse: true
        passwordCharacter: "•"
        passwordMaskDelay: 0
        font.family: field.theme.textFamily
        font.pixelSize: Math.round(16 * field.s)
        Keys.onReturnPressed: field.accepted()
        Keys.onEnterPressed: field.accepted()
        onTextEdited: field.edited()
    }

    Image {
        id: caps
        visible: field.showCaps
        anchors.right: parent.right
        anchors.rightMargin: Math.round(5 * field.s)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(14 * field.s)
        height: width
        sourceSize: Qt.size(width * 2, height * 2)
        source: Qt.resolvedUrl("../icons/capslock.svg")
        opacity: 0.7
    }
}
