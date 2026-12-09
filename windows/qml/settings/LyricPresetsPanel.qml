pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components/Icons.js" as Icons

ColumnLayout {
    id: presetPanel
    required property var page
    required property var tokens
    property string iconFontFamily: ""
    property bool appearance: false

    readonly property var rows: appearance ? page.appearancePresetRows : page.lyricPresetRows
    readonly property string selectedName: appearance ? page.effectiveAppearancePresetName : page.effectivePresetName
    readonly property bool builtIn: {
        for (let i = 0; i < rows.length; i++)
            if (rows[i].value === selectedName) return rows[i].builtIn
        return true
    }
    readonly property string objectPrefix: appearance ? "appearancePreset" : "lyricPreset"

    spacing: 10

    RowLayout {
        Layout.fillWidth: true

        SettingsChoice {
            page: presetPanel.page; tokens: presetPanel.tokens; iconFontFamily: presetPanel.iconFontFamily
            objectName: presetPanel.objectPrefix + "Choice"
            Layout.fillWidth: true
            Layout.maximumWidth: 350
            model: presetPanel.rows
            Accessible.name: presetPanel.appearance
                           ? qsTranslate("SettingsPage", "Appearance preset")
                           : qsTranslate("SettingsPage", "Lyric style preset")
            currentIndex: {
                for (let i = 0; i < presetPanel.rows.length; i++)
                    if (presetPanel.rows[i].value === presetPanel.selectedName) return i
                return -1
            }
            onActivated: if (currentIndex >= 0) {
                const name = presetPanel.rows[currentIndex].value
                if (presetPanel.appearance) {
                    presetPanel.page.selectedAppearancePresetName = name
                    presetPanel.page.controller.applyAppearancePreset(name)
                } else {
                    presetPanel.page.selectedPresetName = name
                    presetPanel.page.controller.applyLyricPreset(name)
                }
            }
        }

        Item { Layout.fillWidth: true }

        SettingsButton {
            page: presetPanel.page; tokens: presetPanel.tokens
            objectName: presetPanel.objectPrefix + "Save"
            text: qsTranslate("SettingsPage", "Save as")
            frosted: true
            onClicked: presetPanel.page.editPresetName("save", presetPanel.appearance)
        }

        SettingsButton {
            page: presetPanel.page; tokens: presetPanel.tokens
            objectName: presetPanel.objectPrefix + "Rename"
            text: Icons.glyph("pencil")
            font.family: presetPanel.iconFontFamily
            implicitWidth: 36
            enabled: !!presetPanel.selectedName && !presetPanel.builtIn
            Accessible.name: qsTranslate("SettingsPage", "Rename preset")
            hint: qsTranslate("SettingsPage", "Rename preset")
            onClicked: presetPanel.page.editPresetName("rename", presetPanel.appearance)
        }

        SettingsButton {
            page: presetPanel.page; tokens: presetPanel.tokens
            objectName: presetPanel.objectPrefix + "Delete"
            text: Icons.glyph("trash-2")
            font.family: presetPanel.iconFontFamily
            implicitWidth: 36
            enabled: !!presetPanel.selectedName && !presetPanel.builtIn
            Accessible.name: qsTranslate("SettingsPage", "Delete preset")
            hint: qsTranslate("SettingsPage", "Delete preset")
            onClicked: presetPanel.page.requestDeletePreset(presetPanel.appearance)
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 6
        SettingsButton {
            page: presetPanel.page; tokens: presetPanel.tokens
            text: qsTranslate("SettingsPage", "Import settings")
            onClicked: presetPanel.page.openImportDialog()
        }
        SettingsButton {
            page: presetPanel.page; tokens: presetPanel.tokens
            text: qsTranslate("SettingsPage", "Export settings")
            onClicked: presetPanel.page.openExportDialog()
        }
    }

    RowLayout {
        visible: !presetPanel.appearance
        Layout.fillWidth: true

        SettingsChoice {
            id: lyricResetScope
            page: presetPanel.page; tokens: presetPanel.tokens; iconFontFamily: presetPanel.iconFontFamily
            model: [
                { label: qsTranslate("SettingsPage", "Main lyrics"), value: "main" },
                { label: qsTranslate("SettingsPage", "Desktop lyrics"), value: "desktop" },
                { label: qsTranslate("SettingsPage", "All lyric styles"), value: "all" }
            ]
            Accessible.name: qsTranslate("SettingsPage", "Lyric reset scope")
            Layout.fillWidth: true
            Layout.maximumWidth: 260
        }

        Item { Layout.fillWidth: true }

        SettingsButton {
            page: presetPanel.page; tokens: presetPanel.tokens
            text: qsTranslate("SettingsPage", "Restore lyric defaults")
            onClicked: presetPanel.page.requestResetLyrics(lyricResetScope.model[lyricResetScope.currentIndex].value)
        }
    }
}
