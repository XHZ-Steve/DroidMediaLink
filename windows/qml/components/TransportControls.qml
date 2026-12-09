pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Icons.js" as Icons

RowLayout {
    id: controls
    required property var controller
    required property var tokens
    property string iconFontFamily: ""
    property bool compact: false
    property real rasterScale: 1
    property Item backdrop: null
    property bool water: false
    property bool light: false
    property bool liquid: true
    property bool motion: true
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property var dockMaterial: ({})
    property color backgroundColor: tokens.base
    property color foreground: tokens.text
    property color accent: tokens.accent

    function supports(cmd) {
        return controller && controller.online && controller.commands.indexOf(cmd) >= 0
    }

    spacing: compact ? 4 : 10

    ActionButton {
        tokens: controls.tokens
        iconFontFamily: controls.iconFontFamily
        foreground: controls.foreground
        accent: controls.accent
        light: controls.light
        liquid: controls.liquid
        motion: controls.motion
        motionRate: controls.interfaceMotionRate
        hintSource: controls.backdrop
        text: qsTranslate("Main", "Previous")
        iconName: "skip-back"
        Accessible.name: text
        enabled: controls.supports("previous")
        onClicked: controls.controller.command("previous")
    }

    ActionButton {
        id: transportPlay
        objectName: "primaryTransport"
        tokens: controls.tokens
        iconFontFamily: controls.iconFontFamily
        foreground: controls.foreground
        accent: controls.accent
        light: controls.light
        liquid: controls.liquid
        motion: controls.motion
        motionRate: controls.interfaceMotionRate
        hintSource: controls.backdrop
        text: controls.controller && controls.controller.playing ? qsTranslate("Main", "Pause") : qsTranslate("Main", "Play")
        Accessible.name: text
        enabled: controls.supports(controls.controller && controls.controller.playing ? "pause" : "play") || controls.supports("toggle")
        implicitWidth: controls.compact ? 44 : 48
        implicitHeight: implicitWidth
        font.pixelSize: 24
        background: GlassMaterial {
            rasterScale: controls.rasterScale
            sourceItem: controls.backdrop
            glassEnabled: controls.water
            motionRate: controls.glassMotionRate
            active: Window.window && Window.window.visible
            motion: controls.motion
            configuration: Object.assign({}, controls.dockMaterial, {
                glassRadius: width / 2, glassOpacity: 0.06, glassBlur: 1.4,
                glassRefraction: 1.6, glassDistortion: 1.2, glassEdgeGlow: 0.65, glassEdgeWidth: 1.7
            })
            cornerRadius: width / 2
            dark: !controls.light
            backdropColor: controls.backgroundColor
            tintColor: controls.accent
            fallbackColor: controls.accent
            opacity: parent.enabled ? (parent.down ? 0.8 : 1) : 0.3
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: transportPlay.visualFocus ? 2 : 0
                border.color: controls.foreground
            }
        }
        contentItem: Text {
            text: Icons.glyph(controls.controller && controls.controller.playing ? "pause" : "play")
            color: controls.water ? controls.foreground : controls.tokens.accentText
            font.family: controls.iconFontFamily
            font.pixelSize: 26
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        onClicked: controls.controller.command(
            controls.supports("toggle") ? "toggle" : (controls.controller.playing ? "pause" : "play")
        )
    }

    ActionButton {
        tokens: controls.tokens
        iconFontFamily: controls.iconFontFamily
        foreground: controls.foreground
        accent: controls.accent
        light: controls.light
        liquid: controls.liquid
        motion: controls.motion
        motionRate: controls.interfaceMotionRate
        hintSource: controls.backdrop
        text: qsTranslate("Main", "Next")
        iconName: "skip-forward"
        Accessible.name: text
        enabled: controls.supports("next")
        onClicked: controls.controller.command("next")
    }
}
