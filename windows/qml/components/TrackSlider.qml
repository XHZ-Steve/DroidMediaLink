pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Slider {
    id: track
    required property var tokens
    property color foreground: tokens.text
    property color accent: tokens.accent
    property bool light: false
    property bool motion: true

    implicitHeight: 32
    leftPadding: 6
    rightPadding: 6

    Behavior on value {
        enabled: track.motion && !track.pressed && track.Window.window && track.Window.window.visible
        NumberAnimation { duration: tokens.progressMotion; easing.type: Easing.Linear }
    }

    background: Rectangle {
        x: track.leftPadding
        y: track.topPadding + track.availableHeight / 2 - 1.5
        implicitWidth: 160
        implicitHeight: 3
        width: track.availableWidth
        height: 3
        radius: 2
        color: track.light ? "#24303b60" : "#30e0e5ff"
        opacity: track.enabled ? 1 : 0.35

        Rectangle {
            width: track.visualPosition * parent.width
            height: 3
            radius: 2
            color: track.accent
        }
    }

    handle: Rectangle {
        x: track.leftPadding + track.visualPosition * (track.availableWidth - width)
        y: track.topPadding + track.availableHeight / 2 - height / 2
        implicitWidth: track.pressed ? 14 : 10
        implicitHeight: width
        radius: width / 2
        color: track.accent
        opacity: track.enabled ? 1 : 0.35
        border.width: track.visualFocus ? 2 : 0
        border.color: track.foreground
    }
}
