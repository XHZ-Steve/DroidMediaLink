pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import "Icons.js" as Icons

Button {
    id: button
    required property var tokens
    property string iconFontFamily: ""
    property string iconName: ""
    property bool primary: false
    property color foreground: tokens.text
    property color accent: tokens.accent
    property bool light: false
    property bool liquid: true
    property bool motion: true
    property real motionRate: 1
    property Item hintSource: null

    implicitHeight: tokens.control
    implicitWidth: iconName ? 40 : Math.max(72, contentItem.implicitWidth + 28)
    hoverEnabled: true
    Accessible.name: text

    background: Rectangle {
        radius: tokens.radius
        color: button.primary ? button.accent
             : button.down ? tokens.controlPressed
             : button.checked ? tokens.controlSelected
             : button.hovered ? tokens.controlHover
             : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: button.accent
        Behavior on color { ColorAnimation { duration: tokens.fast } }
    }

    contentItem: Text {
        text: button.iconName ? Icons.glyph(button.iconName) : button.text
        font.family: button.iconName ? button.iconFontFamily : tokens.family
        font.pixelSize: button.iconName ? 20 : tokens.body
        font.weight: button.primary ? Font.DemiBold : Font.Medium
        color: button.primary ? tokens.accentText : button.checked ? button.accent : button.foreground
        opacity: button.enabled ? 1 : 0.35
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    GlassHint {
        parent: button
        text: button.text
        visible: button.iconName.length > 0 && button.hovered
        delay: 650
        light: button.light
        glassTone: button.tokens.glassTone
        liquid: button.liquid
        motion: button.motion
        motionRate: button.motionRate
        foreground: button.foreground
        surface: tokens.elevated
        materialSource: button.hintSource
    }
}
