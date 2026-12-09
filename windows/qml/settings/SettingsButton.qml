pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Button {
    id: button
    required property var page
    required property var tokens
    property bool capsule: false
    property bool frosted: false
    property bool busy: false
    property string hint: ""
    property bool hintOnFocus: false

    onHoveredChanged: page.offerHint(button)
    onVisualFocusChanged: page.offerHint(button)
    onHintChanged: page.offerHint(button)
    onVisibleChanged: if (!visible) page.clearHintFor(button)

    implicitHeight: 36
    implicitWidth: Math.max(36, Math.max(labelItem.implicitWidth, 18) + 22)
    font.family: tokens.family
    font.pixelSize: tokens.body
    hoverEnabled: true

    contentItem: Item {
        implicitWidth: Math.max(labelItem.implicitWidth, 18)
        implicitHeight: Math.max(labelItem.implicitHeight, 18)

        Label {
            id: labelItem
            anchors.centerIn: parent
            width: parent.width
            visible: !button.busy
            text: button.text
            textFormat: Text.PlainText
            color: button.enabled ? button.page.textColor : button.tokens.faintText
            font: button.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        Image {
            anchors.centerIn: parent
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            smooth: true
            visible: button.busy
            opacity: 0.85
            readonly property string col: encodeURIComponent(button.page.textColor.toString())
            source: visible
                ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><circle cx='12' cy='12' r='9' fill='none' stroke='" + col + "' stroke-opacity='0.24' stroke-width='2.4'/><path d='M12 3a9 9 0 0 1 9 9' fill='none' stroke='" + col + "' stroke-width='2.4' stroke-linecap='round'/></svg>"
                : ""
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 760
                loops: Animation.Infinite
                running: button.busy && button.visible
            }
        }
    }

    background: Rectangle {
        radius: button.capsule ? height / 2 : button.tokens.radius
        color: button.down ? button.tokens.pressed
             : button.checked ? button.tokens.selected
             : button.hovered ? button.tokens.hover
             : button.frosted ? Qt.rgba(button.tokens.elevated.r, button.tokens.elevated.g, button.tokens.elevated.b, button.page.light ? 0.45 : 0.24)
             : "transparent"
        border.color: button.visualFocus ? button.page.accent : button.frosted ? button.tokens.border : "transparent"
        border.width: button.visualFocus || button.frosted ? 1 : 0
        Behavior on color { ColorAnimation { duration: button.tokens.fast } }
    }
}
