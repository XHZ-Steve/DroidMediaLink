pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Switch {
    id: toggle
    required property var tokens
    property color accent: tokens.accent
    property bool compact: false

    implicitWidth: compact ? 50 : 48
    implicitHeight: compact ? 32 : tokens.control
    padding: 0
    contentItem: Item {}

    indicator: Rectangle {
        x: (toggle.width - width) / 2
        y: (toggle.height - height) / 2
        implicitWidth: toggle.compact ? 42 : 40
        implicitHeight: 24
        radius: 12
        color: toggle.checked ? toggle.accent : tokens.controlSurface
        border.width: toggle.compact ? 1 : (toggle.visualFocus ? 2 : 1)
        border.color: toggle.visualFocus ? toggle.accent : tokens.controlBorder

        Behavior on color { ColorAnimation { duration: tokens.fast } }

        Rectangle {
            width: 18
            height: 18
            radius: 9
            y: 3
            x: toggle.checked ? (parent.width - width - 3) : 3
            color: toggle.checked ? (tokens.glassLight ? "#ffffff" : tokens.accentText) : tokens.controlThumb
            border.width: toggle.checked && tokens.glassLight ? 1 : 0
            border.color: Qt.rgba(0, 0, 0, 0.10)
            Behavior on x { NumberAnimation { duration: tokens.fast; easing.type: Easing.OutCubic } }
        }
    }
}
