pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "../components"
import "../components/Motion.js" as Motion

GlassDialog {
    id: colorPicker
    objectName: "settingsColorPicker"
    required property var page
    required property var tokens

    materialSource: page.materialSource
    configuration: { const revision = page.settingsRevision; return page.controller ? page.controller.appearanceConfig("popup") : ({}) }
    light: page.light
    motion: page.motion
    foreground: page.textColor
    surface: tokens.elevated
    accent: page.accent
    motionRate: Motion.rate(page.controller, page.settingsRevision, "interface")
    highContrast: page.highContrast
    glassEnabled: !page.highContrast && page.value("appearance/style", "liquid") === "liquid"

    anchors.centerIn: Overlay.overlay
    readonly property real planeSize: Math.max(110, Math.min(245, page.width - 125, page.height - 224))
    width: planeSize + 80
    padding: 18
    spacing: 12
    standardButtons: Dialog.Ok | Dialog.Cancel

    property Item targetRow: null
    property real hue: 0
    property real saturation: 0
    property real brightness: 1
    property real alpha: 1
    property color previousColor: "transparent"
    readonly property color selected: Qt.hsva(hue, saturation, brightness, alpha)

    function readColor(value) {
        if (!/^#(?:[0-9a-f]{6}|[0-9a-f]{8})$/i.test(value)) return false
        const color = Qt.color(value)
        if (color.hsvHue >= 0) hue = color.hsvHue
        saturation = color.hsvSaturation
        brightness = color.hsvValue
        alpha = color.a
        return true
    }

    function choose(row) {
        targetRow = row
        title = row.descriptor.label
        readColor(String(row.currentValue === "auto" ? page.accent : row.currentValue))
        previousColor = selected
        hexColor.text = Qt.binding(function() { return String(colorPicker.selected) })
        open()
    }

    onAccepted: if (targetRow) { readColor(hexColor.text.trim()); targetRow.commit(selected.toString()) }
    onClosed: targetRow = null

    contentItem: ColumnLayout {
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                id: saturationPlane
                objectName: "settingsColorPlane"
                Layout.preferredWidth: colorPicker.planeSize
                Layout.preferredHeight: colorPicker.planeSize
                radius: 6
                color: Qt.hsva(colorPicker.hue, 1, 1, 1)
                layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: paletteMask
                }

                Rectangle {
                    id: paletteMask
                    anchors.fill: parent
                    radius: 6
                    visible: false
                    layer.enabled: true
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "white" }
                        GradientStop { position: 1; color: "#00ffffff" }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#00000000" }
                        GradientStop { position: 1; color: "black" }
                    }
                }
                Rectangle {
                    width: 16; height: 16; radius: 8
                    color: Qt.hsva(colorPicker.hue, colorPicker.saturation, colorPicker.brightness, 1)
                    border.color: "white"; border.width: 2
                    x: colorPicker.saturation * (parent.width - width)
                    y: (1 - colorPicker.brightness) * (parent.height - height)
                }
                MouseArea {
                    anchors.fill: parent
                    function select(x, y) {
                        colorPicker.saturation = Math.max(0, Math.min(1, x / width))
                        colorPicker.brightness = 1 - Math.max(0, Math.min(1, y / height))
                    }
                    onPressed: function(mouse) { select(mouse.x, mouse.y) }
                    onPositionChanged: function(mouse) { if (pressed) select(mouse.x, mouse.y) }
                }
            }

            Slider {
                id: hueSlider
                orientation: Qt.Vertical
                Layout.fillHeight: true
                implicitWidth: 26
                value: colorPicker.hue
                stepSize: 0.005
                Accessible.name: qsTranslate("SettingsPage", "Hue")
                onMoved: colorPicker.hue = value
                background: Rectangle {
                    x: (hueSlider.width - width) / 2
                    y: hueSlider.topPadding
                    width: 12
                    height: hueSlider.availableHeight
                    radius: 4
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#f55" }
                        GradientStop { position: 1 / 6; color: "#f5f" }
                        GradientStop { position: 2 / 6; color: "#55f" }
                        GradientStop { position: 3 / 6; color: "#5ff" }
                        GradientStop { position: 4 / 6; color: "#5f5" }
                        GradientStop { position: 5 / 6; color: "#ff5" }
                        GradientStop { position: 1; color: "#f55" }
                    }
                }
                handle: Rectangle {
                    x: (hueSlider.width - width) / 2
                    y: hueSlider.topPadding + hueSlider.visualPosition * (hueSlider.availableHeight - height)
                    width: 22; height: 10; radius: 4
                    color: Qt.hsva(colorPicker.hue, 1, 1, 1)
                    border.color: hueSlider.visualFocus ? colorPicker.page.accent : "white"
                    border.width: 2
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label { text: qsTranslate("SettingsPage", "Opacity"); color: colorPicker.tokens.secondaryText }

            Slider {
                id: alphaSlider
                Layout.fillWidth: true
                implicitHeight: 24
                value: colorPicker.alpha
                stepSize: 0.01
                Accessible.name: qsTranslate("SettingsPage", "Opacity")
                onMoved: colorPicker.alpha = value
                background: Rectangle {
                    x: alphaSlider.leftPadding
                    y: (alphaSlider.height - height) / 2
                    width: alphaSlider.availableWidth
                    height: 7
                    radius: 3
                    border.width: 1; border.color: colorPicker.tokens.border
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: colorPicker.tokens.surface }
                        GradientStop { position: 1; color: Qt.hsva(colorPicker.hue, colorPicker.saturation, colorPicker.brightness, 1) }
                    }
                }
                handle: Rectangle {
                    x: alphaSlider.leftPadding + alphaSlider.visualPosition * (alphaSlider.availableWidth - width)
                    y: (alphaSlider.height - height) / 2
                    width: 14; height: 14; radius: 7
                    color: colorPicker.page.textColor
                    border.width: alphaSlider.visualFocus ? 2 : 1
                    border.color: alphaSlider.visualFocus ? colorPicker.page.accent : colorPicker.tokens.surface
                }
            }

            Label {
                text: Math.round(colorPicker.alpha * 100) + "%"
                color: colorPicker.page.textColor
                Layout.minimumWidth: 36
                horizontalAlignment: Text.AlignRight
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Row {
                spacing: 2
                Rectangle { width: 24; height: 30; radius: 4; color: colorPicker.previousColor; border.width: 1; border.color: colorPicker.tokens.border }
                Rectangle { width: 24; height: 30; radius: 4; color: colorPicker.selected; border.width: 1; border.color: colorPicker.tokens.border }
            }
            GlassField {
                id: hexColor
                tokens: colorPicker.tokens
                foreground: colorPicker.page.textColor
                accent: colorPicker.page.accent
                light: colorPicker.page.light
                translucent: true
                objectName: "settingsColorHex"
                Layout.fillWidth: true
                text: String(colorPicker.selected)
                maximumLength: 9
                Accessible.name: qsTranslate("SettingsPage", "Hex color")
                onEditingFinished: colorPicker.readColor(text.trim())
            }
        }
    }
}
