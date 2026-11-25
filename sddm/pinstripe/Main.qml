// Pinstripe — an early-Aqua style SDDM theme (Qt 6)
//
// Card geometry is laid out in "design pixels" for a 1080-line screen
// (measured from 10.1/10.2-era login screenshots) and multiplied by pin.s.
import QtQuick
import QtQml
import QtQuick.Effects
import "components"

Rectangle {
    id: root

    width: 1920
    height: 1080
    color: "#6f9fd8"

    readonly property bool isPrimary: typeof primaryScreen === "undefined" ? true : primaryScreen
    readonly property bool showLogin: isPrimary || pin.loginOnAllScreens
    property string view: "list"            // list | password
    property int userIndex: 0
    property int hoverIndex: 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property bool busy: false
    property string message: ""
    property real shakeOffset: 0
    property bool loggingIn: false

    FontLoader { id: textFont; source: "fonts/DejaVuSans.ttf" }
    FontLoader { id: titleFont; source: "fonts/EBGaramond12-Regular.otf" }

    // ---------------------------------------------------------------- config
    QtObject {
        id: pin

        function str(key, fallback) {
            var v = (typeof config.stringValue === "function") ? config.stringValue(key) : config[key];
            return (v === undefined || v === null || ("" + v) === "") ? fallback : ("" + v);
        }
        function bool(key, fallback) {
            var v = str(key, "").toLowerCase();
            return v === "" ? fallback : (v === "true" || v === "yes" || v === "1" || v === "on");
        }
        function num(key, fallback) {
            var v = parseFloat(str(key, ""));
            return isNaN(v) ? fallback : v;
        }
        function url(key, fallback) {
            var v = str(key, fallback);
            if (v === "") return "";
            if (v.indexOf("/") === 0) return "file://" + v;
            return Qt.resolvedUrl(v);
        }
        function px(v) { return Math.round(v * s); }

        readonly property real s: Math.min(root.width / 1920, root.height / 1080) * num("uiScale", 1.0)

        readonly property string textFamily: str("textFont", textFont.name)
        readonly property string titleFamily: str("titleFont", titleFont.name)
        readonly property real titleCondense: num("titleCondense", 0.84)

        // System Settings → Login Screen → "Change background" writes type/background/color
        readonly property string backgroundType: str("type", str("backgroundType", "image"))
        readonly property url background: url("background", "backgrounds/water.jpg")
        readonly property url backgroundPoster: url("backgroundPoster", "")
        readonly property string backgroundFill: str("backgroundFill", "crop")
        readonly property color backgroundColor: str("color", str("backgroundColor", "#6f9fd8"))

        readonly property bool showEmblem: bool("showEmblem", true)
        readonly property url emblem: url("emblem", "images/emblem.png")
        readonly property string title: str("title", "Fedora Linux")
        readonly property string subtitle: str("subtitle", sddm.hostName)
        readonly property real cardY: num("cardPosition", 0.5)

        readonly property bool skipUserList: bool("skipUserList", false)
        readonly property bool showSleep: bool("showSleep", false)
        readonly property bool showRestart: bool("showRestart", true)
        readonly property bool showShutDown: bool("showShutDown", true)
        // always: show power buttons even if the system says they are unavailable (as OS X did)
        readonly property bool powerAlways: str("powerButtons", "always") === "always"
        // auto: only when there is more than one session to choose from
        readonly property string sessionMenu: str("showSessionMenu", "auto")
        readonly property bool pulseDefault: bool("pulseDefaultButton", true)
        readonly property bool shakeOnFail: bool("shakeOnFail", true)
        readonly property bool showProgress: bool("showProgress", true)
        readonly property string failText: str("failText", "")

        // not "showClock": System Settings writes that key for Breeze
        readonly property bool showClock: bool("showMenuClock", false)
        readonly property bool use24h: str("clockFormat", "12h") === "24h"
        readonly property bool showAmPm: bool("showAmPm", false)
        readonly property string clockDayFormat: str("clockDayFormat", "ddd")
        readonly property color clockColor: str("clockColor", "#16345e")

        readonly property bool loginOnAllScreens: bool("loginOnAllScreens", false)
    }

    // ------------------------------------------------------ users & sessions
    property var users: []
    property var sessions: []
    readonly property var user: users.length > userIndex && userIndex >= 0 ? users[userIndex] : null
    readonly property bool showSessions: pin.sessionMenu === "true" || (pin.sessionMenu === "auto" && sessions.length > 1)

    Instantiator {
        model: userModel
        delegate: QtObject {
            property string name: model.name
            property string realName: model.realName || ""
            property string icon: model.icon || ""
        }
        onObjectAdded: function(index, object) {
            var a = root.users.slice(); a.splice(index, 0, object); root.users = a;
            root.userIndex = userModel.lastIndex >= 0 ? userModel.lastIndex : 0;
            root.hoverIndex = root.userIndex;
            if (pin.skipUserList && root.users.length === 1) root.choose(0);
        }
        onObjectRemoved: function(index, object) {
            var a = root.users.slice(); a.splice(index, 1); root.users = a;
        }
    }
    Instantiator {
        model: sessionModel
        delegate: QtObject { property string name: model.name }
        onObjectAdded: function(index, object) {
            var a = root.sessions.slice(); a.splice(index, 0, object); root.sessions = a;
        }
        onObjectRemoved: function(index, object) {
            var a = root.sessions.slice(); a.splice(index, 1); root.sessions = a;
        }
    }

    function displayName(u) { return u ? (u.realName !== "" ? u.realName : u.name) : "" }

    function choose(i) {
        userIndex = i;
        hoverIndex = i;
        message = "";
        view = "password";
        password.text = "";
        password.forceActiveFocus();
    }
    function back() {
        if (busy) return;
        view = "list";
        password.text = "";
        message = "";
        sessionPopup.open = false;
        keyCatcher.forceActiveFocus();
    }
    function login() {
        if (busy || !user) return;
        busy = true;
        message = "";
        sddm.login(user.name, password.text, sessionIndex);
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            password.text = "";
            root.message = pin.failText;
            if (pin.shakeOnFail) shake.restart();
            password.forceActiveFocus();
        }
        function onLoginSucceeded() { root.loggingIn = true }
        function onInformationMessage(m) { root.message = m }
    }

    SequentialAnimation {
        id: shake
        NumberAnimation { target: root; property: "shakeOffset"; to: -22 * pin.s; duration: 50; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 20 * pin.s; duration: 80 }
        NumberAnimation { target: root; property: "shakeOffset"; to: -16 * pin.s; duration: 75 }
        NumberAnimation { target: root; property: "shakeOffset"; to: 12 * pin.s; duration: 70 }
        NumberAnimation { target: root; property: "shakeOffset"; to: -6 * pin.s; duration: 60 }
        NumberAnimation { target: root; property: "shakeOffset"; to: 0; duration: 50 }
    }

    // ------------------------------------------------------------ background
    Background {
        anchors.fill: parent
        type: pin.backgroundType
        source: pin.background
        poster: pin.backgroundPoster
        fallbackColor: pin.backgroundColor
        fillMode: pin.backgroundFill
    }

    // ------------------------------------------------- optional clock (off)
    Text {
        id: clock
        visible: pin.showClock && root.isPrimary
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: pin.px(12)
        anchors.rightMargin: pin.px(18)
        property date now: new Date()
        Timer { interval: 1000; running: clock.visible; repeat: true; triggeredOnStart: true; onTriggered: clock.now = new Date() }
        text: {
            var h = clock.now.getHours(), m = clock.now.getMinutes();
            var hh = pin.use24h ? (h < 10 ? "0" + h : h) : (h % 12 === 0 ? 12 : h % 12);
            var t = Qt.formatDate(clock.now, pin.clockDayFormat) + "  " + hh + ":" + (m < 10 ? "0" : "") + m;
            if (!pin.use24h && pin.showAmPm) t += h < 12 ? " AM" : " PM";
            return t;
        }
        color: pin.clockColor
        style: Text.Raised
        styleColor: Qt.rgba(1, 1, 1, 0.5)
        font.family: pin.textFamily
        font.pixelSize: pin.px(14)
        font.weight: Font.Medium
    }

    // ------------------------------------------------------------------ card
    Item {
        id: card
        visible: root.showLogin

        // extra users push the card taller; one user fits the classic 675×475
        readonly property int extraRows: root.view === "list" ? Math.max(0, root.users.length - 1) : 0
        width: pin.px(675)
        height: pin.px(475 + extraRows * 76)
        x: Math.round((root.width - width) / 2 + root.shakeOffset)
        y: Math.round(root.height * pin.cardY - height / 2)
        // Successful login: zoom the card out and fade it, leaving just the
        // background so the hand-off to the (matching) splash screen is seamless.
        // SDDM may close the greeter mid-animation, so keep it short.
        opacity: root.loggingIn ? 0 : 1
        scale: root.loggingIn ? 0.67 : 1
        Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }

        RectangularShadow {
            anchors.fill: parent
            offset.x: 3 * pin.s
            offset.y: 8 * pin.s
            blur: 30 * pin.s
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
                sourceSize: Qt.size(4, Math.max(2, Math.round(4 * pin.s)))
            }
        }

        // ---- header: emblem, title, subtitle ---------------------------
        Image {
            visible: pin.showEmblem
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(40)
            width: pin.px(96)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: pin.emblem
            smooth: true
            mipmap: true
        }

        // title, horizontally condensed like the classic Garamond wordmark
        Item {
            id: titleBox
            anchors.horizontalCenter: parent.horizontalCenter
            width: titleText.implicitWidth * pin.titleCondense
            height: titleText.implicitHeight
            y: pin.px(190) - titleText.baselineOffset

            Text {
                id: titleText
                visible: false
                text: pin.title
                color: "#111111"
                font.family: pin.titleFamily
                font.pixelSize: pin.px(64)
            }
            MultiEffect {
                source: titleText
                width: titleText.implicitWidth
                height: titleText.implicitHeight
                transform: Scale { xScale: pin.titleCondense }
                shadowEnabled: true
                shadowColor: "black"
                shadowOpacity: 0.3
                shadowBlur: 0.45
                shadowVerticalOffset: 3 * pin.s
                shadowHorizontalOffset: 1 * pin.s
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(207)
            visible: text !== ""
            text: pin.subtitle
            color: "#a6a6a6"
            font.family: pin.textFamily
            font.pixelSize: pin.px(19)
            font.letterSpacing: 0.8 * pin.s
        }

        // ---- list view: users + Sleep / Restart / Shut Down --------------
        Column {
            id: userList
            visible: root.view === "list"
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(266)
            spacing: pin.px(4)

            Repeater {
                model: root.users
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool hot: area.containsMouse || (root.hoverIndex === index && keyCatcher.activeFocus && root.users.length > 1)
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: rowContent.width + pin.px(24)
                    height: pin.px(72)
                    radius: pin.px(6)
                    color: hot ? Qt.rgba(0.22, 0.48, 0.88, 0.13) : "transparent"
                    border.width: hot ? 1 : 0
                    border.color: Qt.rgba(0.22, 0.48, 0.88, 0.32)

                    Row {
                        id: rowContent
                        anchors.centerIn: parent
                        spacing: pin.px(14)
                        UserPicture {
                            theme: pin
                            size: pin.px(65)
                            source: row.modelData.icon
                            name: root.displayName(row.modelData)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.displayName(row.modelData)
                            color: "#000000"
                            font.family: pin.textFamily
                            font.pixelSize: pin.px(19)
                        }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.choose(row.index)
                    }
                }
            }
        }

        Row {
            visible: root.view === "list"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: pin.px(20)
            spacing: 0
            RoundButton {
                visible: pin.showSleep && (pin.powerAlways || sddm.canSuspend)
                width: pin.px(120)
                theme: pin
                text: qsTr("Sleep")
                icon: Qt.resolvedUrl("icons/sleep.svg")
                onClicked: sddm.suspend()
            }
            RoundButton {
                visible: pin.showRestart && (pin.powerAlways || sddm.canReboot)
                width: pin.px(120)
                theme: pin
                text: qsTr("Restart")
                icon: Qt.resolvedUrl("icons/restart.svg")
                onClicked: sddm.reboot()
            }
            RoundButton {
                visible: pin.showShutDown && (pin.powerAlways || sddm.canPowerOff)
                width: pin.px(120)
                theme: pin
                text: qsTr("Shut Down")
                icon: Qt.resolvedUrl("icons/power.svg")
                onClicked: sddm.powerOff()
            }
        }

        // ---- password view ----------------------------------------------
        Row {
            visible: root.view === "password"
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(251)
            spacing: pin.px(19)
            UserPicture {
                theme: pin
                size: pin.px(66)
                source: root.user ? root.user.icon : ""
                name: root.displayName(root.user)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.displayName(root.user)
                color: "#000000"
                font.family: pin.textFamily
                font.pixelSize: pin.px(19)
            }
        }

        AquaField {
            id: password
            visible: root.view === "password" && !root.busy
            theme: pin
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(340)
            width: pin.px(134)
            height: pin.px(29)
            echoMode: TextInput.Password
            enabled: !root.busy
            showCaps: typeof keyboard !== "undefined" && keyboard !== null && !!keyboard.capsLock
            onAccepted: root.login()
            onEdited: root.message = ""
            Keys.onEscapePressed: root.back()
        }

        Text {
            visible: root.view === "password" && !root.busy
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(375)
            text: root.message !== "" ? root.message
                  : (password.showCaps ? qsTr("Caps Lock is on") : qsTr("Password"))
            color: root.message !== "" || password.showCaps ? "#8a1c1c" : "#000000"
            font.family: pin.textFamily
            font.pixelSize: pin.px(14)
        }

        // checking: barber pole + "Logging In…"
        BarberPole {
            id: checking
            visible: root.view === "password" && root.busy && pin.showProgress
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(365)
            width: pin.px(166)
            height: pin.px(24)
        }
        Text {
            visible: root.view === "password" && root.busy
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(398)
            text: qsTr("Logging In…")
            color: "#000000"
            font.family: pin.textFamily
            font.pixelSize: pin.px(15)
        }

        // corner buttons
        RoundButton {
            id: goBack
            visible: root.view === "password" && !root.busy && !(pin.skipUserList && root.users.length === 1)
            theme: pin
            x: pin.px(91) - width / 2
            y: pin.px(393)
            size: 42
            text: qsTr("Go Back")
            icon: Qt.resolvedUrl("icons/goback.svg")
            onClicked: root.back()
        }
        RoundButton {
            visible: root.view === "password" && !root.busy
            theme: pin
            x: card.width - pin.px(112) - width / 2
            y: pin.px(393)
            size: 42
            text: qsTr("Log In")
            icon: Qt.resolvedUrl("icons/home.svg")
            blue: true
            pulse: pin.pulseDefault
            onClicked: root.login()
        }

        AquaPopup {
            id: sessionPopup
            z: 10
            visible: root.view === "password" && !root.busy && root.showSessions
            theme: pin
            anchors.horizontalCenter: parent.horizontalCenter
            y: pin.px(420)
            label: qsTr("Session:")
            items: root.sessions.map(function(x) { return x.name })
            currentIndex: root.sessionIndex
            onActivated: function(i) { root.sessionIndex = i; password.forceActiveFocus() }
        }
    }

    // keyboard handling while the user list is showing.
    // The greeter can receive a synthetic key press as its windows appear, so
    // keys are ignored for a moment after start-up, and Space is not a shortcut.
    Timer { id: keyArm; interval: 800; running: true }
    Item {
        id: keyCatcher
        focus: root.view === "list"
        Keys.onPressed: function(event) {
            if (keyArm.running || event.isAutoRepeat) return;
            if (event.key === Qt.Key_Up) {
                root.hoverIndex = Math.max(0, root.hoverIndex - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                root.hoverIndex = Math.min(root.users.length - 1, root.hoverIndex + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.choose(root.hoverIndex);
                event.accepted = true;
            }
        }
    }

    Component.onCompleted: if (view === "list") keyCatcher.forceActiveFocus()
}
