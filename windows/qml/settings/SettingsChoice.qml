pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Icons.js" as Icons
import "../components/Motion.js" as Motion

ComboBox {
    id: choice
    required property var page
    required property var tokens
    property string iconFontFamily: ""

    implicitHeight: 36
    implicitWidth: 180
    font.family: tokens.family
    font.pixelSize: tokens.body
    textRole: "label"
    valueRole: "value"
    palette.text: page.textColor
    palette.buttonText: page.textColor
    palette.base: tokens.elevated
    palette.window: tokens.elevated
    palette.highlight: page.accent
    palette.highlightedText: tokens.accentText

    background: Rectangle {
        radius: choice.tokens.radius
        color: choice.pressed
             ? choice.tokens.controlPressed
             : choice.tokens.controlFieldFill
        border.width: 1
        border.color: choice.visualFocus ? choice.page.accent : choice.tokens.controlBorder
    }

    contentItem: Label {
        leftPadding: 10
        rightPadding: 30
        text: choice.displayText
        textFormat: Text.PlainText
        color: choice.page.textColor
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font: choice.font
    }

    indicator: Text {
        x: choice.width - width - 11
        y: (choice.height - height) / 2
        text: Icons.glyph("chevron-down")
        font.family: choice.iconFontFamily
        font.pixelSize: 14
        color: choice.tokens.toneOverridden ? (choice.tokens.glassLight ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(0.12, 0.14, 0.20, 0.78)) : choice.tokens.secondaryText
    }

    delegate: ItemDelegate {
        id: choiceOption
        required property var modelData
        required property int index
        width: choice.popup.availableWidth
        implicitHeight: 38
        text: modelData.label
        highlighted: choice.highlightedIndex === index

        contentItem: RowLayout {
            Label {
                Layout.fillWidth: true
                text: choiceOption.text
                textFormat: Text.PlainText
                color: choice.page.textColor
                elide: Text.ElideRight
                leftPadding: 8
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                text: Icons.glyph("check")
                visible: choice.currentIndex === choiceOption.index
                font.family: choice.iconFontFamily
                font.pixelSize: 14
                color: choice.page.accent
                rightPadding: 8
            }
        }

        background: Rectangle {
            radius: 8
            color: choiceOption.down ? choice.tokens.controlPressed
                 : choiceOption.highlighted ? choice.tokens.controlSelected
                 : choiceOption.hovered ? choice.tokens.controlHover
                 : "transparent"
        }
    }

    popup: Popup {
        id: choiceMenu
        popupType: Popup.Item
        y: choice.height + 6
        width: Math.max(180, choice.width)
        padding: 6
        implicitHeight: Math.min(288, contentItem.implicitHeight + 12)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        contentItem: ListView {
            implicitHeight: contentHeight
            clip: true
            spacing: 2
            model: choiceMenu.visible ? choice.delegateModel : null
            currentIndex: choice.highlightedIndex
            highlightMoveDuration: 0
            ScrollIndicator.vertical: ScrollIndicator {}
        }

        background: GlassMaterial {
            sourceItem: choice.page.materialSource
            glassEnabled: choice.page.value("appearance/style", "liquid") === "liquid"
            active: choiceMenu.visible && choice.page.visible
            motion: choice.page.motion
            motionRate: Motion.rate(choice.page.controller, choice.page.settingsRevision, "glass")
            configuration: { choice.page.settingsRevision; return choice.page.controller ? choice.page.controller.appearanceConfig("popup") : ({}) }
            cornerRadius: 16
            dark: !choice.page.light
            backdropColor: choice.tokens.base
            tintColor: choice.tokens.elevated
            fallbackColor: choice.tokens.elevated
        }

        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: choice.page.duration(130); easing.type: Easing.OutCubic } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: choice.page.duration(90) } }
    }
}
