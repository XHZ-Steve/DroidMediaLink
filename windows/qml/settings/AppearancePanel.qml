pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

RowLayout {
    id: appearancePanel
    required property var page
    required property var tokens
    required property int sectionIndex
    property string iconFontFamily: ""

    property string scope: page.scopeFor(sectionIndex)
    property var choices: page.scopeChoices(sectionIndex)
    property bool inherited: {
        page.settingsRevision
        return scope !== "global" && page.controller ? page.controller.appearanceInherited(scope) : false
    }

    Layout.fillWidth: true

    SettingsChoice {
        page: appearancePanel.page
        tokens: appearancePanel.tokens
        iconFontFamily: appearancePanel.iconFontFamily
        objectName: "appearanceScope-" + appearancePanel.sectionIndex
        Layout.fillWidth: true
        Layout.maximumWidth: 260
        model: appearancePanel.choices
        Accessible.name: qsTranslate("SettingsPage", "Appearance scope")
        currentIndex: {
            for (let i = 0; i < appearancePanel.choices.length; i++)
                if (appearancePanel.choices[i].value === appearancePanel.scope) return i
            return 0
        }
        onActivated: appearancePanel.page.setScope(appearancePanel.sectionIndex, appearancePanel.choices[currentIndex].value)
    }

    Item { Layout.fillWidth: true }

    Label {
        visible: appearancePanel.scope !== "global"
        text: qsTranslate("SettingsPage", "Use global settings")
        color: appearancePanel.page.textColor
    }

    GlassToggle {
        tokens: appearancePanel.tokens
        accent: appearancePanel.page.accent
        compact: true
        visible: appearancePanel.scope !== "global"
        checked: appearancePanel.inherited
        Accessible.name: qsTranslate("SettingsPage", "Use global settings")
        onClicked: appearancePanel.page.controller.setAppearanceInherited(appearancePanel.scope, checked)
    }

    SettingsChoice {
        page: appearancePanel.page
        tokens: appearancePanel.tokens
        iconFontFamily: appearancePanel.iconFontFamily
        visible: appearancePanel.scope === "global"
        Layout.preferredWidth: 155
        Accessible.name: qsTranslate("SettingsPage", "Appearance preset")
        model: [{ label: qsTranslate("SettingsPage", "Preset"), value: "" }].concat(
            appearancePanel.page.appearancePresetRows.filter(function(row) { return row.builtIn })
        )
        currentIndex: 0
        onActivated: if (currentIndex > 0) {
            const name = model[currentIndex].value
            appearancePanel.page.selectedAppearancePresetName = name
            appearancePanel.page.controller.applyAppearancePreset(name)
            currentIndex = 0
        }
    }
}
