import QtQuick
import QtMultimedia

// Video, image or plain-colour background.
// For video, the poster image is shown until the first frame arrives
// (and stays as the fallback if the video can't be played).
Item {
    id: bg

    property string type: "video"        // video | image | color
    property url source
    property url poster
    property color fallbackColor: "#0b1220"
    property string fillMode: "crop"     // crop | fit | stretch
    property real playbackRate: 1.0
    property bool playing: true

    readonly property int imageFill: fillMode === "fit" ? Image.PreserveAspectFit
                                   : fillMode === "stretch" ? Image.Stretch
                                   : Image.PreserveAspectCrop

    Rectangle {
        anchors.fill: parent
        color: bg.fallbackColor
    }

    Image {
        id: still
        anchors.fill: parent
        visible: bg.type !== "color" && status === Image.Ready
        source: bg.type === "image" ? bg.source : (bg.type === "video" ? bg.poster : "")
        fillMode: bg.imageFill
        asynchronous: false
        smooth: true
        cache: true
    }

    Loader {
        anchors.fill: parent
        active: bg.type === "video" && bg.source.toString() !== ""
        sourceComponent: Item {
            VideoOutput {
                id: output
                anchors.fill: parent
                fillMode: bg.fillMode === "fit" ? VideoOutput.PreserveAspectFit
                        : bg.fillMode === "stretch" ? VideoOutput.Stretch
                        : VideoOutput.PreserveAspectCrop
                opacity: player.position > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            }
            MediaPlayer {
                id: player
                source: bg.source
                videoOutput: output
                loops: MediaPlayer.Infinite
                playbackRate: bg.playbackRate
                // no audioOutput: the login screen stays silent
                Component.onCompleted: if (bg.playing) play()
            }
            Connections {
                target: bg
                function onPlayingChanged() { bg.playing ? player.play() : player.pause() }
            }
        }
    }
}
