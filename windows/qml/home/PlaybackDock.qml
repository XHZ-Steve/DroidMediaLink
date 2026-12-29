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
            id: capsuleProgress
            property real pendingSeekValue: 0
            property bool seekActive: false
            rasterScale: dockHost.rasterScale
            anchors.left: parent.left
            anchors.right: parent.right
            height: playbackDock.height / 2 + 20
            radius: playbackDock.height / 2
            visible: playbackDock.capsule
            from: 0
            to: Math.max(1, dockHost.controller.duration)
            enabled: dockHost.supports("seek")
            accent: dockHost.accent
            light: !playbackDock.effectiveDark
            trackColor: !playbackDock.effectiveDark ? "#4024303b" : "#4a080c16"
            Accessible.name: qsTranslate("Main", "Playback position")
            Binding on value {
                when: !capsuleProgress.pressed && !capsuleProgress.seekActive
                value: dockHost.controller.position
                restoreMode: Binding.RestoreNone
            }
            onPressedChanged: {
                if (pressed) {
                    seekActive = true
                    pendingSeekValue = value
                } else if (seekActive) {
                    const target = pendingSeekValue
                    dockHost.controller.command("seek", target)
                    seekActive = false
                }
            }
            onMoved: {
                if (pressed) pendingSeekValue = value
                else dockHost.controller.command("seek", value)
            }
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
                    text: dockHost.formatTime(capsuleProgress.pressed ? capsuleProgress.value : trackSlider.pressed ? trackSlider.value : dockHost.controller.position)
                    Layout.preferredWidth: 36
                }

                TrackSlider {
                    id: trackSlider
                    property real pendingSeekValue: 0
                    property bool seekActive: false
                    Layout.fillWidth: true
                    tokens: dockHost.tokens
                    foreground: dockHost.foreground
                    accent: dockHost.accent
                    light: dockHost.light
                    motion: dockHost.motion
                    from: 0
                    to: Math.max(1, dockHost.controller.duration)
                    enabled: dockHost.supports("seek")
                    Accessible.name: qsTranslate("Main", "Playback position")
                    Binding on value {
                        when: !trackSlider.pressed && !trackSlider.seekActive
                        value: dockHost.controller.position
                        restoreMode: Binding.RestoreNone
                    }
                    onPressedChanged: {
                        if (pressed) {
                            seekActive = true
                            pendingSeekValue = value
                        } else if (seekActive) {
                            const target = pendingSeekValue
                            dockHost.controller.command("seek", target)
                            seekActive = false
                        }
                    }
                    onMoved: {
                        if (pressed) pendingSeekValue = value
                        else dockHost.controller.command("seek", value)
                    }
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
                        implicitWidth: 36
                        implicitHeight: 36
                        padding: 0
                        checked: dockHost.controller.favoriteKnown && dockHost.controller.favorited
                        text: dockHost.controller.favoriteKnown && dockHost.controller.favorited
                            ? qsTranslate("Main", "Remove from favorites")
                            : qsTranslate("Main", "Add to favorites")
                        contentItem: Item {
                            implicitWidth: 18
                            implicitHeight: 18
                            Image {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                fillMode: Image.PreserveAspectFit
                                sourceSize: Qt.size(36, 36)
                                smooth: true
                                readonly property string col: encodeURIComponent(dockHost.light ? dockHost.foreground.toString() : "#FFFFFF")
                                source: favoriteButton.checked
                                    ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='" + col + "'/></svg>"
                                    : "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='none' stroke='" + col + "' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/></svg>"
                            }
                        }
                        onClicked: {
                            if (dockHost.controller.favoritePending) return
                            dockHost.controller.command(
                                "favorite",
                                dockHost.controller.favoriteKnown && dockHost.controller.favorited ? 0 : 1
                            )
                        }
                    }

                    Label {
                        visible: playbackDock.capsule
                        anchors.left: favoriteButton.visible ? favoriteButton.right : dockLyricsControl.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        color: dockHost.muted
                        font.pixelSize: dockHost.tokens.caption
                        text: dockHost.formatTime(capsuleProgress.pressed ? capsuleProgress.value : trackSlider.pressed ? trackSlider.value : dockHost.controller.position)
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
