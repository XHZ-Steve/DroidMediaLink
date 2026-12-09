pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import "../components"
import "../components/Motion.js" as Motion

Item {
    id: dialogs
    required property var page
    required property var tokens

    function openCacheFolder() { cacheFolder.open() }
    function openExport() { exportFile.open() }
    function openImport() { importFile.open() }
    function openDiagnostics() { diagnosticsFile.open() }
    function openReset() { resetDialog.open() }
    function openPresetName() { presetNameDialog.open() }
    function openPresetDelete() { presetDeleteDialog.open() }
    function openClearCache() { cacheDialog.open() }

    component ConfirmDialog: GlassDialog {
        materialSource: dialogs.page.materialSource
        configuration: { const revision = dialogs.page.settingsRevision; return dialogs.page.controller ? dialogs.page.controller.appearanceConfig("popup") : ({}) }
        light: dialogs.page.light
        motion: dialogs.page.motion
        foreground: dialogs.page.textColor
        surface: dialogs.tokens.elevated
        accent: dialogs.page.accent
        motionRate: Motion.rate(dialogs.page.controller, dialogs.page.settingsRevision, "interface")
        highContrast: dialogs.page.highContrast
        glassEnabled: !dialogs.page.highContrast && dialogs.page.value("appearance/style", "liquid") === "liquid"
    }

    component PresetFooter: Item {
        id: presetFooter
        required property GlassDialog dialog
        default property alias actions: buttons.data
        implicitHeight: buttons.implicitHeight + dialog.footerBottomInset
        RowLayout {
            id: buttons
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.leftMargin: presetFooter.dialog.footerInset; anchors.rightMargin: anchors.leftMargin
            spacing: 8
            Item { Layout.fillWidth: true }
        }
    }

    FolderDialog {
        id: cacheFolder
        title: qsTranslate("SettingsPage", "Cache folder")
        onAccepted: if (dialogs.page.controller) dialogs.page.controller.setCacheDirectory(selectedFolder)
    }

    ConfirmDialog {
        id: resetDialog
        objectName: "resetSettingsConfirm"
        title: qsTranslate("SettingsPage", "Restore defaults?")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(420, dialogs.page.width - 24)
        standardButtons: Dialog.Ok | Dialog.Cancel
        palette.window: dialogs.tokens.elevated
        palette.windowText: dialogs.page.textColor
        palette.buttonText: dialogs.page.textColor
        contentItem: Label {
            text: dialogs.page.pendingReset.kind === "all"
                ? qsTranslate("SettingsPage", "This replaces your settings. Paired devices are kept.")
                : dialogs.page.pendingReset.kind === "appearance"
                ? qsTranslate("SettingsPage", "This restores all appearance parameters for this scope.")
                : qsTranslate("SettingsPage", "This restores the options in this section.")
            color: dialogs.page.textColor
            wrapMode: Text.Wrap
        }
        onAccepted: {
            if (dialogs.page.pendingReset.kind === "all") dialogs.page.controller.resetSettings()
            else if (dialogs.page.pendingReset.kind === "lyrics") dialogs.page.controller.resetLyricSettings(dialogs.page.pendingReset.scope)
            else if (dialogs.page.pendingReset.kind === "appearance") dialogs.page.controller.resetAppearance(dialogs.page.pendingReset.scope)
            else dialogs.page.controller.resetSettingsGroup(dialogs.page.pendingReset.group, dialogs.page.pendingReset.section)
        }
    }

    ConfirmDialog {
        id: presetNameDialog
        objectName: "presetNameDialog"
        title: dialogs.page.presetNameAction === "rename"
             ? qsTranslate("SettingsPage", "Rename preset")
             : qsTranslate("SettingsPage", "Save preset")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(380, dialogs.page.width - 24)
        padding: 20
        onOpened: {
            presetNameField.text = dialogs.page.presetNameAction === "rename" ? dialogs.page.presetRenameFrom : ""
            presetNameField.forceActiveFocus()
            presetNameField.selectAll()
        }
        contentItem: GlassField {
            id: presetNameField
            tokens: dialogs.tokens
            foreground: dialogs.page.textColor
            accent: dialogs.page.accent
            light: dialogs.page.light
            translucent: true
            objectName: "presetNameField"
            placeholderText: qsTranslate("SettingsPage", "Preset name")
            maximumLength: 64
            Accessible.name: placeholderText
            onAccepted: if (dialogs.page.validPresetName(text, dialogs.page.presetRenameFrom)) presetNameDialog.accept()
        }
        footer: PresetFooter {
            dialog: presetNameDialog
            SettingsButton { page: dialogs.page; tokens: dialogs.tokens; text: qsTranslate("SettingsPage", "Cancel"); onClicked: presetNameDialog.reject() }
            SettingsButton {
                page: dialogs.page; tokens: dialogs.tokens
                objectName: "presetNameSave"
                text: qsTranslate("SettingsPage", "Save")
                frosted: true
                enabled: dialogs.page.validPresetName(presetNameField.text, dialogs.page.presetRenameFrom)
                onClicked: presetNameDialog.accept()
            }
        }
        onAccepted: {
            const name = presetNameField.text.trim()
            if (!dialogs.page.validPresetName(name, dialogs.page.presetRenameFrom)) return
            if (dialogs.page.appearancePresetDialog) {
                if (dialogs.page.presetNameAction === "rename") dialogs.page.controller.renameAppearancePreset(dialogs.page.presetRenameFrom, name)
                else if (!dialogs.page.controller.saveAppearancePreset(name)) return
                dialogs.page.selectedAppearancePresetName = name
            } else {
                if (dialogs.page.presetNameAction === "rename") dialogs.page.controller.renameLyricPreset(dialogs.page.presetRenameFrom, name)
                else dialogs.page.controller.saveLyricPreset(name)
                dialogs.page.selectedPresetName = name
            }
        }
    }

    ConfirmDialog {
        id: presetDeleteDialog
        objectName: "presetDeleteDialog"
        title: qsTranslate("SettingsPage", "Delete preset?")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(380, dialogs.page.width - 24)
        padding: 20
        property string presetName: ""
        onOpened: presetName = dialogs.page.managedPresetName
        contentItem: Label {
            text: qsTranslate("SettingsPage", "The saved style “%1” will be removed.").arg(presetDeleteDialog.presetName)
            color: dialogs.page.textColor
            wrapMode: Text.Wrap
        }
        footer: PresetFooter {
            dialog: presetDeleteDialog
            SettingsButton { page: dialogs.page; tokens: dialogs.tokens; text: qsTranslate("SettingsPage", "Cancel"); onClicked: presetDeleteDialog.reject() }
            SettingsButton { page: dialogs.page; tokens: dialogs.tokens; objectName: "presetDeleteConfirm"; text: qsTranslate("SettingsPage", "Delete"); onClicked: presetDeleteDialog.accept() }
        }
        onAccepted: {
            if (dialogs.page.appearancePresetDialog) {
                dialogs.page.controller.deleteAppearancePreset(presetName)
                dialogs.page.selectedAppearancePresetName = ""
            } else {
                dialogs.page.controller.deleteLyricPreset(presetName)
                dialogs.page.selectedPresetName = ""
            }
        }
    }

    ConfirmDialog {
        id: cacheDialog
        objectName: "clearLyricsConfirm"
        title: qsTranslate("SettingsPage", "Clear lyrics cache?")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(420, dialogs.page.width - 24)
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label {
            text: qsTranslate("SettingsPage", "Cached lyrics will be removed.")
            color: dialogs.page.textColor
            wrapMode: Text.Wrap
        }
        palette.window: dialogs.tokens.elevated
        palette.windowText: dialogs.page.textColor
        palette.buttonText: dialogs.page.textColor
        onAccepted: dialogs.page.controller.clearLyricsCache()
    }

    FileDialog {
        id: exportFile
        title: qsTranslate("SettingsPage", "Export settings")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "json"
        nameFilters: [qsTranslate("SettingsPage", "JSON files (*.json)")]
        onAccepted: dialogs.page.controller.exportSettings(selectedFile)
    }

    FileDialog {
        id: importFile
        title: qsTranslate("SettingsPage", "Import settings")
        nameFilters: [qsTranslate("SettingsPage", "JSON files (*.json)")]
        onAccepted: dialogs.page.controller.importSettings(selectedFile)
    }

    FileDialog {
        id: diagnosticsFile
        title: qsTranslate("SettingsPage", "Export diagnostics")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "json"
        nameFilters: [qsTranslate("SettingsPage", "JSON files (*.json)")]
        onAccepted: dialogs.page.controller.exportDiagnostics(selectedFile)
    }
}
