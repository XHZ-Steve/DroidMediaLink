pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Icons.js" as Icons

Item {
    id: row
    required property var page
    required property var tokens
    required property var descriptor
    property string iconFontFamily: ""
    property bool appearance: false
    property int sectionIndex: page.activeSection
    property string scope: page.scopeFor(sectionIndex)
    property string key: descriptor.key || ""
    property string kind: descriptor.type || "bool"
    property var currentValue: {
        page.settingsRevision
        if (!appearance) return page.value(key, descriptor.defaultValue)
        const config = page.controller ? page.controller.appearanceConfig(scope) : ({})
        return config[key] === undefined ? descriptor.defaultValue : config[key]
    }
    property bool editable: {
        page.settingsRevision
        return !appearance || !page.controller || scope === "global" || !page.controller.appearanceInherited(scope)
    }

    readonly property real arrival: page.optionArrival(row, page.activeGroupReveal, 0.54)
    opacity: Math.min(1, arrival * 1.55)
    transform: Translate { y: page.arrivalOffset(row.arrival, 12) }
    implicitHeight: 44
    Layout.fillWidth: true
    objectName: "setting-" + (appearance ? "appearance/" : "") + key
    activeFocusOnTab: true

    property var pendingValue
    property bool hasPending: false

    function commitNow(value) {
        if (!page.controller) return
        if (appearance) page.controller.setAppearance(scope, key, value)
        else page.save(key, value)
    }

    function flush() {
        if (hasPending) {
            hasPending = false
            numericCommit.stop()
            commitNow(pendingValue)
        }
    }

    function commit(value) {
        if (["real", "number", "int"].indexOf(kind) >= 0) {
            pendingValue = value
            hasPending = true
            numericCommit.restart()
        } else {
            commitNow(value)
        }
    }

    function cacheSize() {
        const info = page.controller && page.controller.cacheUsage
        if (!info) return ""
        const bytes = info[row.key === "action/clearCoverArtCache" ? "coverBytes" : "lyricBytes"]
        return bytes === undefined ? "" : qsTranslate("SettingsPage", "%1 MB").arg((bytes / 1048576).toFixed(1))
    }

    Timer { id: numericCommit; interval: 130; onTriggered: row.flush() }
    Component.onDestruction: flush()
    HoverHandler { id: rowHover }

    Rectangle {
        anchors.fill: parent
        radius: row.tokens.radius
        color: row.page.highlightedKey === (row.appearance ? "appearance/" : "") + row.key ? row.tokens.selected : "transparent"
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 4
        spacing: 8

        Label {
            Layout.fillWidth: true
            text: row.descriptor.label || row.key
            textFormat: Text.PlainText
            color: row.page.textColor
            font.family: row.tokens.family
            font.pixelSize: row.tokens.body
            elide: Text.ElideRight
            Accessible.ignored: true
        }

        SettingsButton {
            page: row.page; tokens: row.tokens
            visible: !!row.descriptor.help
            text: Icons.glyph("info")
            font.family: row.iconFontFamily
            font.pixelSize: 16
            implicitWidth: 30
            Accessible.name: qsTranslate("SettingsPage", "Help for %1").arg(row.descriptor.label)
            hintOnFocus: true
            hint: row.descriptor.help || ""
        }

        GlassToggle {
            tokens: row.tokens; accent: row.page.accent; compact: true
            objectName: "editor-" + row.key
            visible: row.kind === "bool"
            enabled: row.editable
            checked: row.currentValue === true
            Accessible.name: row.descriptor.label
            onClicked: row.commit(checked)
        }

        RowLayout {
            visible: row.kind === "real" || row.kind === "number" || row.kind === "int"
            enabled: row.editable
            spacing: 8
            Layout.fillWidth: false
            Layout.preferredWidth: Math.min(260, row.page.width * 0.43)
            Layout.maximumWidth: Layout.preferredWidth

            Slider {
                id: numberSlider
                Layout.fillWidth: true
                implicitHeight: 32
                from: row.descriptor.min === undefined ? 0 : row.descriptor.min
                to: row.descriptor.max === undefined ? 1 : row.descriptor.max
                stepSize: row.descriptor.step || 0.01
                value: Number(row.currentValue)
                Accessible.name: row.descriptor.label
                onMoved: row.commit(row.kind === "int" ? Math.round(value) : value)

                background: Rectangle {
                    x: numberSlider.leftPadding
                    y: numberSlider.topPadding + (numberSlider.availableHeight - height) / 2
                    implicitHeight: 4
                    width: numberSlider.availableWidth
                    height: implicitHeight
                    radius: 2
                    color: row.tokens.controlBorder
                    Rectangle { width: numberSlider.visualPosition * parent.width; height: parent.height; radius: 2; color: row.page.accent }
                }

                handle: Rectangle {
                    x: numberSlider.leftPadding + numberSlider.visualPosition * (numberSlider.availableWidth - width)
                    y: numberSlider.topPadding + (numberSlider.availableHeight - height) / 2
                    implicitWidth: 14; implicitHeight: 14; radius: 7
                    color: numberSlider.enabled ? row.page.accent : row.tokens.faintText
                    border.width: numberSlider.visualFocus ? 2 : (row.tokens.glassLight ? 1 : 0)
                    border.color: numberSlider.visualFocus ? row.page.textColor : Qt.rgba(1, 1, 1, 0.55)
                }
            }

            GlassField {
                id: numberField
                tokens: row.tokens; foreground: row.page.textColor; accent: row.page.accent; light: row.page.light; translucent: true
                objectName: "number-" + row.key
                Layout.preferredWidth: 70
                text: Number(row.currentValue).toFixed(row.kind === "int" ? 0 : (row.descriptor.step || 1) < 0.1 ? 2 : (row.descriptor.step || 1) < 1 ? 1 : 0)
                horizontalAlignment: Text.AlignRight
                inputMethodHints: Qt.ImhFormattedNumbersOnly
                Accessible.name: row.descriptor.label
                onEditingFinished: {
                    const value = Number(text)
                    if (text.trim().length && isFinite(value) && value >= numberSlider.from && value <= numberSlider.to) {
                        row.commit(row.kind === "int" ? Math.round(value) : value)
                        return
                    }
                    text = Number(row.currentValue).toFixed(row.kind === "int" ? 0 : (row.descriptor.step || 1) < 0.1 ? 2 : (row.descriptor.step || 1) < 1 ? 1 : 0)
                }
            }
        }

        SettingsChoice {
            page: row.page; tokens: row.tokens; iconFontFamily: row.iconFontFamily
            objectName: "enum-" + row.key
            visible: row.kind === "enum"
            enabled: row.editable
            Layout.preferredWidth: Math.min(240, row.page.width * 0.42)
            Layout.maximumWidth: Layout.preferredWidth
            model: row.descriptor.options || []
            currentIndex: {
                const options = row.descriptor.options || []
                for (let i = 0; i < options.length; i++)
                    if (options[i].value === row.currentValue) return i
                return -1
            }
            Accessible.name: row.descriptor.label
            onActivated: if (currentIndex >= 0) row.commit(row.descriptor.options[currentIndex].value)
        }

        RowLayout {
            visible: row.kind === "color"
            enabled: row.editable
            spacing: 6

            GlassField {
                id: colorText
                tokens: row.tokens; foreground: row.page.textColor; accent: row.page.accent; light: row.page.light; translucent: true
                objectName: "color-" + row.key
                Layout.preferredWidth: 110
                text: String(row.currentValue)
                Accessible.name: row.descriptor.label
                onEditingFinished: { row.commit(text.trim()); text = String(row.currentValue) }
            }

            SettingsButton {
                page: row.page; tokens: row.tokens
                objectName: "pick-color-" + row.key
                implicitWidth: 32
                Accessible.name: qsTranslate("SettingsPage", "Choose %1").arg(row.descriptor.label)
                onClicked: row.page.openColorPicker(row)
                background: Rectangle {
                    anchors.centerIn: parent
                    width: 24; height: 24; radius: 7
                    color: row.currentValue === "auto" ? row.page.accent : String(row.currentValue)
                    border.width: 1; border.color: row.tokens.border
                }
            }
        }

        GlassField {
            tokens: row.tokens; foreground: row.page.textColor; accent: row.page.accent; light: row.page.light; translucent: true
            objectName: "shortcut-" + row.key
            visible: row.kind === "shortcut"
            enabled: row.editable
            Layout.preferredWidth: Math.min(230, row.page.width * 0.42)
            Layout.maximumWidth: Layout.preferredWidth
            text: String(row.currentValue || "")
            placeholderText: qsTranslate("SettingsPage", "Press shortcut")
            Accessible.name: row.descriptor.label
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) return
                if ([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta].indexOf(event.key) >= 0) { event.accepted = true; return }
                if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) { text = ""; row.commit(""); event.accepted = true; return }
                let keyName = ""
                if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35) keyName = "F" + (event.key - Qt.Key_F1 + 1)
                else if (event.key >= Qt.Key_A && event.key <= Qt.Key_Z) keyName = String.fromCharCode(event.key)
                else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) keyName = String.fromCharCode(event.key)
                else {
                    const names = {}
                    names[Qt.Key_Space] = "Space"; names[Qt.Key_Left] = "Left"; names[Qt.Key_Right] = "Right"
                    names[Qt.Key_Up] = "Up"; names[Qt.Key_Down] = "Down"; names[Qt.Key_Home] = "Home"
                    names[Qt.Key_End] = "End"; names[Qt.Key_PageUp] = "PgUp"; names[Qt.Key_PageDown] = "PgDown"
                    keyName = names[event.key] || ""
                }
                if (!keyName) return
                let parts = []
                if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl")
                if (event.modifiers & Qt.AltModifier) parts.push("Alt")
                if (event.modifiers & Qt.ShiftModifier) parts.push("Shift")
                if (event.modifiers & Qt.MetaModifier) parts.push("Meta")
                parts.push(keyName)
                text = parts.join("+")
                row.commit(text)
                event.accepted = true
            }
            onEditingFinished: row.commit(text.trim())
        }

        Label {
            visible: row.kind === "action" && (row.key === "action/clearCoverArtCache" || row.key === "action/clearLyricsCache")
            text: row.cacheSize()
            color: row.tokens.secondaryText
            Layout.preferredWidth: 72
            horizontalAlignment: Text.AlignRight
        }

        SettingsButton {
            page: row.page; tokens: row.tokens
            visible: row.kind === "directory"
            text: row.currentValue || qsTranslate("SettingsPage", "Default folder")
            Layout.maximumWidth: Math.min(260, row.page.width * 0.43)
            Accessible.name: row.descriptor.label
            hint: text
            onClicked: row.page.openCacheFolderDialog()
        }

        SettingsButton {
            readonly property bool isUpdateAction: row.descriptor.action === "checkUpdates"
            readonly property bool updateChecking: isUpdateAction && row.page.controller
                && row.page.controller.updateBusy && row.page.controller.updateProgress < 0
            readonly property bool hasUpdate: isUpdateAction && row.page.controller
                && String(row.page.controller.availableUpdateVersion || "").length > 0
            page: row.page; tokens: row.tokens
            visible: row.kind === "action"
            busy: updateChecking
            enabled: !updateChecking && !(isUpdateAction && row.page.controller && row.page.controller.updateBusy)
            frosted: hasUpdate
            text: hasUpdate
                ? qsTranslate("Settings", "Update")
                : (row.descriptor.buttonLabel || qsTranslate("SettingsPage", "Open"))
            Accessible.name: row.descriptor.label
            onClicked: row.page.runAction(row.descriptor)
        }

        Label {
            visible: row.kind === "readonly"
            Layout.maximumWidth: Math.min(260, row.page.width * 0.45)
            text: String(row.currentValue || row.descriptor.value || "")
            textFormat: Text.PlainText
            color: row.tokens.secondaryText
            elide: Text.ElideRight
            Accessible.name: row.descriptor.label
        }

        Item {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 32
            SettingsButton {
                id: resetValue
                page: row.page; tokens: row.tokens
                anchors.fill: parent
                implicitWidth: 30
                visible: row.kind !== "action" && row.kind !== "readonly"
                enabled: row.editable
                opacity: rowHover.hovered || row.activeFocus || visualFocus ? 1 : 0
                text: Icons.glyph("rotate-ccw")
                font.family: row.iconFontFamily
                font.pixelSize: 15
                Accessible.name: qsTranslate("SettingsPage", "Reset %1").arg(row.descriptor.label)
                hint: qsTranslate("SettingsPage", "Reset %1").arg(row.descriptor.label)
                onClicked: {
                    row.hasPending = false
                    numericCommit.stop()
                    if (row.appearance) row.page.controller.resetAppearanceValue(row.scope, row.key)
                    else row.page.controller.resetSetting(row.key)
                }
            }
        }
    }
}
