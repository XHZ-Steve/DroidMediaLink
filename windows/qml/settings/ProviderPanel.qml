pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Icons.js" as Icons

ColumnLayout {
    id: providerPanel
    required property var page
    required property var tokens
    property string iconFontFamily: ""
    property bool covers: false

    spacing: 6

    function busy(status) {
        return ["testing", "searching", "downloading", "decoding"].indexOf(status) >= 0
    }

    function detail(row) {
        if (!covers) return page.providerCapabilities(row.capabilities)
        const parts = []
        if (row.width > 0 && row.height > 0) parts.push(row.width + "×" + row.height)
        if (row.elapsedMs !== undefined) parts.push(row.elapsedMs + " ms")
        if (row.cached) parts.push(qsTranslate("SettingsPage", "Cached"))
        if (row.experimental) parts.push(qsTranslate("SettingsPage", "Experimental"))
        return parts.join(" · ")
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            text: providerPanel.covers
                ? qsTranslate("SettingsPage", "Current cover source")
                : qsTranslate("SettingsPage", "Current source")
            color: providerPanel.tokens.secondaryText
            font.pixelSize: providerPanel.tokens.caption
        }
        Label {
            Layout.fillWidth: true
            text: providerPanel.covers
                ? (providerPanel.page.controller && providerPanel.page.controller.coverSource || "")
                : providerPanel.page.providerName(providerPanel.page.controller && providerPanel.page.controller.lyricProvider ? providerPanel.page.controller.lyricProvider : "")
            textFormat: Text.PlainText
            color: providerPanel.page.textColor
            elide: Text.ElideRight
        }
        SettingsButton {
            page: providerPanel.page; tokens: providerPanel.tokens
            text: qsTranslate("SettingsPage", "Manual search")
            frosted: true
            onClicked: providerPanel.covers ? providerPanel.page.matchCoverRequested() : providerPanel.page.matchLyricsRequested()
        }
    }

    ListView {
        id: providerList
        objectName: providerPanel.covers ? "coverProviderList" : "lyricProviderList"
        Layout.fillWidth: true
        Layout.preferredHeight: count * 56
        interactive: false
        clip: false
        model: providerPanel.covers ? providerPanel.page.coverProviderRows : providerPanel.page.providerRows

        delegate: Item {
            id: providerRow
            required property int index
            required property var modelData
            width: providerList.width
            height: 56
            z: providerDrag.active ? 10 : 0
            property string enabledKey: modelData.enabledKey || "lyrics/providers/" + modelData.id + "/enabled"

            Item {
                anchors.fill: parent
                transform: Translate { y: providerDrag.active ? providerDrag.activeTranslation.y : 0 }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: providerPanel.tokens.radius
                    color: providerDrag.active ? providerPanel.tokens.selected : "transparent"
                    border.width: providerDrag.active ? 1 : 0
                    border.color: providerPanel.tokens.border
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Item {
                        id: grip
                        objectName: (providerPanel.covers ? "cover-provider-drag-" : "provider-drag-") + providerRow.modelData.id
                        Layout.preferredWidth: 30
                        Layout.fillHeight: true
                        activeFocusOnTab: true
                        readonly property bool dragActive: providerDrag.active
                        readonly property real dragOffset: providerDrag.activeTranslation.y
                        property real pendingDragOffset: 0
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTranslate("SettingsPage", "Move %1").arg(providerRow.modelData.name)

                        Text {
                            anchors.centerIn: parent
                            text: Icons.glyph("grip-vertical")
                            font.family: providerPanel.iconFontFamily
                            font.pixelSize: 18
                            color: grip.activeFocus ? providerPanel.page.accent : providerPanel.tokens.secondaryText
                        }

                        HoverHandler { cursorShape: Qt.SizeVerCursor }

                        DragHandler {
                            id: providerDrag
                            target: null
                            xAxis.enabled: false
                            yAxis.enabled: true
                            onActiveTranslationChanged: if (providerDrag.active) grip.pendingDragOffset = providerDrag.activeTranslation.y
                            onActiveChanged: {
                                if (providerDrag.active) grip.pendingDragOffset = 0
                                else providerPanel.page.moveProvider(providerRow.index, providerRow.index + Math.round(grip.pendingDragOffset / providerRow.height), providerPanel.covers)
                            }
                        }

                        Keys.onUpPressed: function(event) { providerPanel.page.moveProvider(providerRow.index, providerRow.index - 1, providerPanel.covers); event.accepted = true }
                        Keys.onDownPressed: function(event) { providerPanel.page.moveProvider(providerRow.index, providerRow.index + 1, providerPanel.covers); event.accepted = true }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Label {
                            Layout.fillWidth: true
                            text: providerRow.modelData.name
                            textFormat: Text.PlainText
                            color: providerPanel.page.textColor
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Label {
                            Layout.fillWidth: true
                            text: providerPanel.detail(providerRow.modelData)
                            textFormat: Text.PlainText
                            color: providerPanel.tokens.secondaryText
                            font.pixelSize: providerPanel.tokens.caption
                            elide: Text.ElideRight
                        }
                    }

                    Label {
                        visible: !!text
                        text: providerPanel.covers && providerRow.modelData.status === "empty"
                            ? qsTranslate("SettingsPage", "No matching cover")
                            : providerPanel.page.providerStatus(providerRow.modelData.status || "unknown")
                        color: providerRow.modelData.status === "available" ? providerPanel.tokens.success
                             : providerRow.modelData.status === "error" ? providerPanel.tokens.danger
                             : providerPanel.tokens.secondaryText
                        font.pixelSize: providerPanel.tokens.caption
                    }

                    SettingsButton {
                        page: providerPanel.page; tokens: providerPanel.tokens
                        objectName: (providerPanel.covers ? "cover-provider-test-" : "provider-test-") + providerRow.modelData.id
                        text: qsTranslate("SettingsPage", "Test")
                        enabled: !providerPanel.busy(providerRow.modelData.status)
                        Accessible.name: qsTranslate("SettingsPage", "Test %1").arg(providerRow.modelData.name)
                        hint: providerRow.modelData.lastError || ""
                        onClicked: providerPanel.covers
                                 ? providerPanel.page.controller.testCoverProvider(providerRow.modelData.id)
                                 : providerPanel.page.controller.testLyricProvider(providerRow.modelData.id)
                    }

                    GlassToggle {
                        tokens: providerPanel.tokens
                        accent: providerPanel.page.accent
                        compact: true
                        objectName: (providerPanel.covers ? "cover-provider-enabled-" : "provider-enabled-") + providerRow.modelData.id
                        checked: providerPanel.page.value(providerRow.enabledKey, providerRow.modelData.enabled !== false) === true
                        Accessible.name: qsTranslate("SettingsPage", "Enable %1").arg(providerRow.modelData.name)
                        onClicked: providerPanel.page.save(providerRow.enabledKey, checked)
                    }
                }
            }
        }
    }
}
