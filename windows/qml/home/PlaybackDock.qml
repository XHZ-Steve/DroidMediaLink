pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Item {
    id: dockHost
    required property var controller
    required property var tokens
    property string iconFontFamily: ""
    property Item materialSource: null
    property var dockMaterial: ({})
    property bool capsule: false
    property bool water: false
    property bool light: false
    property bool liquid: true
    property bool motion: true
    property real glass: 0.16
    property real rasterScale: 1
    property real departureOffset: 0
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property color backgroundColor: tokens.base
    property color foreground: tokens.text
    property color muted: tokens.secondaryText
    property color accent: tokens.accent
    property bool desktopLyricsChecked: false
    property bool windowActive: true

    readonly property alias volumeControl: volumeButton

    signal desktopLyricsToggled()
    signal volumeHoverChanged(bool hovered)
    signal volumeClicked()

    function supports(cmd) {
        return controller && controller.online && controller.commands.indexOf(cmd) >= 0
    }

    function formatTime(ms) {
        var s = Math.max(0, Math.floor(ms / 1000))
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60)
    }

    implicitHeight: capsule ? 84 : 100

    GlassMaterial {
        id: playbackDock
        objectName: "playbackDock"
        property bool capsule: dockHost.capsule
        configuration: capsule ? Object.assign({}, dockHost.dockMaterial, { glassRadius: height / 2 }) : dockHost.dockMaterial
        motion: dockHost.motion
        rasterScale: dockHost.rasterScale
        width: parent.width
        height: parent.height
        y: dockHost.departureOffset
        sourceItem: dockHost.materialSource
        glassEnabled: dockHost.liquid
        motionRate: dockHost.glassMotionRate
        cornerRadius: dockHost.tokens.dockRadius
        dark: !dockHost.light
        active: dockHost.windowActive && visible
        backdropColor: dockHost.backgroundColor
        tintColor: dockHost.tokens.elevated
        tintStrength: dockHost.light ? 0.10 + dockHost.glass * 0.44 : 0.04 + dockHost.glass * 0.25
        fallbackColor: dockHost.tokens.surface

        CapsuleProgress {
            rasterScale: dockHost.rasterScale
            anchors.left: parent.left
            anchors.right: parent.right
            height: playbackDock.height / 2 + 20
            radius: playbackDock.height / 2
            visible: playbackDock.capsule
            from: 0
            to: Math.max(1, dockHost.controller.duration)
            value: dockHost.controller.position
            enabled: dockHost.supports("seek")
            accent: dockHost.accent
            trackColor: dockHost.light ? "#4024303b" : "#38e0e5ff"
            Accessible.name: qsTranslate("Main", "Playback position")
            onPressedChanged: if (!pressed) dockHost.controller.command("seek", value)
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: playbackDock.capsule ? 26 : 18
            anchors.rightMargin: anchors.leftMargin
            anchors.topMargin: playbackDock.capsule ? 16 : 4
            anchors.bottomMargin: playbackDock.capsule ? 16 : 10
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                visible: !playbackDock.capsule
                spacing: 8

                Label {
                    textFormat: Text.PlainText
                    color: dockHost.muted
                    font.pixelSize: dockHost.tokens.caption
                    text: dockHost.formatTime(dockHost.controller.position)
                    Layout.preferredWidth: 36
                }

                TrackSlider {
                    Layout.fillWidth: true
                    tokens: dockHost.tokens
                    foreground: dockHost.foreground
                    accent: dockHost.accent
                    light: dockHost.light
                    motion: dockHost.motion
                    from: 0
                    to: Math.max(1, dockHost.controller.duration)
                    value: dockHost.controller.position
                    enabled: dockHost.supports("seek")
                    Accessible.name: qsTranslate("Main", "Playback position")
                    onPressedChanged: if (!pressed) dockHost.controller.command("seek", value)
                }

                Label {
                    textFormat: Text.PlainText
                    color: dockHost.muted
                    font.pixelSize: dockHost.tokens.caption
                    text: dockHost.formatTime(dockHost.controller.duration)
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: 36
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 48

                    ActionButton {
                        id: dockLyricsControl
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        tokens: dockHost.tokens
                        iconFontFamily: dockHost.iconFontFamily
                        foreground: dockHost.foreground
                        accent: dockHost.accent
                        light: dockHost.light
                        liquid: dockHost.liquid
                        motion: dockHost.motion
                        motionRate: dockHost.interfaceMotionRate
                        hintSource: dockHost.materialSource
                        text: qsTranslate("Main", "Desktop lyrics")
                        iconName: "captions"
                        checked: dockHost.desktopLyricsChecked
                        onClicked: dockHost.desktopLyricsToggled()
                    }

                    ActionButton {
                        id: favoriteButton
                        objectName: "favoriteButton"
                        anchors.left: dockLyricsControl.right
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        tokens: dockHost.tokens
                        iconFontFamily: dockHost.iconFontFamily
                        foreground: dockHost.foreground
                        accent: dockHost.accent
                        light: dockHost.light
                        liquid: dockHost.liquid
                        motion: dockHost.motion
                        motionRate: dockHost.interfaceMotionRate
                        hintSource: dockHost.materialSource
                        visible: dockHost.supports("favorite")
                        enabled: visible
                        iconName: "heart"
                        checked: dockHost.controller.favorited
                        text: dockHost.controller.favoriteKnown && dockHost.controller.favorited
                            ? qsTranslate("Main", "Remove from favorites")
                            : qsTranslate("Main", "Add to favorites")
                        onClicked: dockHost.controller.command(
                            "favorite",
                            dockHost.controller.favoriteKnown && dockHost.controller.favorited ? 0 : 1
                        )
                    }

                    Label {
                        visible: playbackDock.capsule
                        anchors.left: favoriteButton.visible ? favoriteButton.right : dockLyricsControl.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        color: dockHost.muted
                        font.pixelSize: dockHost.tokens.caption
                        text: dockHost.formatTime(dockHost.controller.position)
                    }
                }

                TransportControls {
                    controller: dockHost.controller
                    tokens: dockHost.tokens
                    iconFontFamily: dockHost.iconFontFamily
                    rasterScale: dockHost.rasterScale
                    backdrop: dockHost.materialSource
                    water: dockHost.water
                    light: dockHost.light
                    liquid: dockHost.liquid
                    motion: dockHost.motion
                    interfaceMotionRate: dockHost.interfaceMotionRate
                    glassMotionRate: dockHost.glassMotionRate
                    dockMaterial: dockHost.dockMaterial
                    backgroundColor: dockHost.backgroundColor
                    foreground: dockHost.foreground
                    accent: dockHost.accent
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 48

                    ActionButton {
                        id: volumeButton
                        objectName: "volumeButton"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        tokens: dockHost.tokens
                        iconFontFamily: dockHost.iconFontFamily
                        foreground: dockHost.foreground
                        accent: dockHost.accent
                        light: dockHost.light
                        liquid: dockHost.liquid
                        motion: dockHost.motion
                        motionRate: dockHost.interfaceMotionRate
                        hintSource: dockHost.materialSource
                        text: qsTranslate("Main", "Phone volume")
                        iconName: dockHost.controller.volumeKnown && dockHost.controller.volume <= 0 ? "volume-x" : "volume-2"
                        enabled: dockHost.supports("volume") && dockHost.controller.volumeKnown
                        onHoveredChanged: dockHost.volumeHoverChanged(hovered)
                        onClicked: dockHost.volumeClicked()
                    }

                    Label {
                        visible: playbackDock.capsule
                        anchors.right: volumeButton.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        color: dockHost.muted
                        font.pixelSize: dockHost.tokens.caption
                        text: dockHost.formatTime(dockHost.controller.duration)
                    }
                }
            }
        }
    }
}
