pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Motion.js" as Motion

Popup {
    id: volumePopup
    required property var controller
    required property var tokens
    property Item anchorButton: null
    property Item materialSource: null
    property var popupMaterial: ({})
    property bool light: false
    property bool liquid: true
    property bool motion: true
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property color backgroundColor: tokens.base
    property color foreground: tokens.text
    property color muted: tokens.secondaryText
    property color accent: tokens.accent
    property bool volumeSupported: false

    property bool pinned: false
    property real requestedVolume: 0

    function duration(ms) {
        return motion ? Motion.duration(ms, interfaceMotionRate) : 0
    }

    function cancelDismiss() {
        volumeDismiss.stop()
    }

    function scheduleDismiss() {
        volumeDismiss.restart()
    }

    parent: anchorButton
    x: parent ? (parent.width - width) / 2 : 0
    y: -height - 6
    width: 56
    height: 174
    padding: 8
    modal: false
    focus: false
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

    onClosed: {
        pinned = false
        volumeDismiss.stop()
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: volumePopup.duration(140) }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: volumePopup.duration(140) }
    }

    background: GlassMaterial {
        sourceItem: volumePopup.materialSource
        configuration: volumePopup.popupMaterial
        glassEnabled: volumePopup.liquid
        active: volumePopup.visible
        dark: !volumePopup.light
        backdropColor: volumePopup.backgroundColor
        fallbackColor: volumePopup.tokens.elevated
        motion: volumePopup.motion
        motionRate: volumePopup.glassMotionRate
    }

    contentItem: ColumnLayout {
        spacing: 8

        Label {
            Layout.alignment: Qt.AlignHCenter
            textFormat: Text.PlainText
            color: volumePopup.muted
            font.pixelSize: volumePopup.tokens.caption
            text: volumePopup.controller && volumePopup.controller.volumeKnown
                ? Math.round(volumeSlider.value * 100) + "%"
                : "—"
        }

        Slider {
            id: volumeSlider
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36
            orientation: Qt.Vertical
            from: 0
            to: 1
            value: volumePopup.controller
                 ? (volumePopup.controller.volumePending ? volumePopup.controller.requestedVolume : volumePopup.controller.volume)
                 : 0
            enabled: volumePopup.volumeSupported && volumePopup.controller && volumePopup.controller.volumeKnown
            wheelEnabled: true
            Accessible.name: qsTranslate("Main", "Phone volume")

            onMoved: {
                volumePopup.requestedVolume = value
                if (!volumeSend.running) volumeSend.start()
            }

            onPressedChanged: {
                if (pressed) {
                    volumePopup.requestedVolume = value
                } else {
                    if (volumeSend.running && volumePopup.controller.volumeKnown) {
                        volumePopup.controller.command("volume", volumePopup.requestedVolume)
                    }
                    volumeSend.stop()
                    value = Qt.binding(function() {
                        return volumePopup.controller.volumePending
                             ? volumePopup.controller.requestedVolume
                             : volumePopup.controller.volume
                    })
                    volumeDismiss.restart()
                }
            }

            background: Rectangle {
                x: volumeSlider.leftPadding + (volumeSlider.availableWidth - width) / 2
                y: volumeSlider.topPadding
                width: 4
                implicitHeight: 112
                height: volumeSlider.availableHeight
                radius: 2
                color: volumePopup.light ? "#24303b60" : "#30e0e5ff"

                Rectangle {
                    x: 0
                    y: volumeSlider.visualPosition * parent.height
                    width: 4
                    height: Math.max(0, parent.height - y)
                    radius: 2
                    color: volumePopup.accent
                }
            }

            handle: Rectangle {
                x: volumeSlider.leftPadding + (volumeSlider.availableWidth - width) / 2
                y: volumeSlider.topPadding + volumeSlider.visualPosition * (volumeSlider.availableHeight - height)
                implicitWidth: volumeSlider.pressed ? 16 : 12
                implicitHeight: width
                radius: width / 2
                color: volumePopup.accent
                border.width: volumeSlider.visualFocus ? 2 : 0
                border.color: volumePopup.foreground
            }
        }
    }

    Timer {
        id: volumeSend
        interval: 80
        onTriggered: {
            if (volumePopup.controller.volumeKnown) {
                volumePopup.controller.command("volume", volumePopup.requestedVolume)
            }
            if (!volumeSlider.pressed) {
                volumeSlider.value = Qt.binding(function() {
                    return volumePopup.controller.volumePending
                         ? volumePopup.controller.requestedVolume
                         : volumePopup.controller.volume
                })
            }
        }
    }

    HoverHandler {
        id: volumeHover
        onHoveredChanged: if (hovered) volumeDismiss.stop(); else volumeDismiss.restart()
    }

    Timer {
        id: volumeDismiss
        interval: 350
        onTriggered: {
            if (!volumePopup.pinned
                && !(volumePopup.anchorButton && volumePopup.anchorButton.hovered)
                && !volumeHover.hovered
                && !volumeSlider.pressed) {
                volumePopup.close()
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: volumePopup.visible
        onActivated: volumePopup.close()
    }
}
