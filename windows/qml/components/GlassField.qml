pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

TextField {
    id: field
    required property var tokens
    property color foreground: tokens.text
    property color accent: tokens.accent
    property bool light: false
    property bool translucent: false

    implicitHeight: translucent ? 36 : tokens.control
    color: foreground
    selectionColor: accent
    selectedTextColor: tokens.accentText
    placeholderTextColor: tokens.faintText
    font.family: tokens.family
    font.pixelSize: tokens.body
    leftPadding: translucent ? 9 : 14
    rightPadding: translucent ? 9 : 14
    topPadding: translucent ? 9 : 6
    bottomPadding: translucent ? 9 : 6
    selectByMouse: true

    background: Rectangle {
        radius: tokens.radius
        color: field.translucent
             ? Qt.rgba(tokens.elevated.r, tokens.elevated.g, tokens.elevated.b, field.light ? 0.54 : 0.40)
             : tokens.surface
        border.width: field.translucent ? 1 : (field.visualFocus ? 2 : 1)
        border.color: field.visualFocus ? field.accent : tokens.border
    }
}
