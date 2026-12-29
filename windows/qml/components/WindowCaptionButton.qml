pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Button {
    id: captionButton
    required property var tokens
    property string iconName: ""
    property color foreground: tokens.text
    property color accent: tokens.accent
    property bool light: false
    property bool liquid: true
    property bool motion: true
    property real motionRate: 1
    property Item hintSource: null

    implicitWidth: 42
    implicitHeight: 32
    padding: 0
    display: AbstractButton.IconOnly
    icon.source: "qrc:/icons/window/" + iconName + ".svg"
    icon.width: 14
    icon.height: 14
    icon.color: foreground
    hoverEnabled: true
    Accessible.name: text
    transformOrigin: Item.Center

    background: Rectangle {
        radius: 8
        color: captionButton.down ? tokens.controlPressed : captionButton.hovered ? tokens.controlHover : "transparent"
        border.width: captionButton.visualFocus ? 1 : 0
        border.color: captionButton.accent
    }

    GlassHint {
        parent: captionButton
        text: captionButton.text
        visible: captionButton.hovered
        delay: 650
        light: captionButton.light
        glassTone: captionButton.tokens.glassTone
        liquid: captionButton.liquid
        motion: captionButton.motion
        motionRate: captionButton.motionRate
        foreground: captionButton.foreground
        surface: tokens.elevated
        materialSource: captionButton.hintSource
    }
}
