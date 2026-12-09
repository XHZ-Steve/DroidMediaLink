pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Button {
    id: button
    required property var page
    required property var tokens
    property bool capsule: false
    property bool frosted: false
    property string hint: ""
    property bool hintOnFocus: false

    onHoveredChanged: page.offerHint(button)
    onVisualFocusChanged: page.offerHint(button)
    onHintChanged: page.offerHint(button)
    onVisibleChanged: if (!visible) page.clearHintFor(button)

    implicitHeight: 36
    implicitWidth: Math.max(36, contentItem.implicitWidth + 22)
    font.family: tokens.family
    font.pixelSize: tokens.body
    hoverEnabled: true

    contentItem: Label {
        text: button.text
        textFormat: Text.PlainText
        color: button.enabled ? button.page.textColor : button.tokens.faintText
        font: button.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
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
