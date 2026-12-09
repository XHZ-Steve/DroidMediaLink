pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components/Icons.js" as Icons

ColumnLayout {
    id: devicePanel
    required property var page
    required property var tokens
    required property int sectionIndex
    property string iconFontFamily: ""

    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        Label {
            text: devicePanel.page.controller ? devicePanel.page.controller.status : ""
            textFormat: Text.PlainText
            color: devicePanel.tokens.secondaryText
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        SettingsButton {
            page: devicePanel.page; tokens: devicePanel.tokens
            text: qsTranslate("SettingsPage", "Search devices")
            visible: devicePanel.sectionIndex === 1
            frosted: true
            onClicked: devicePanel.page.searchDevicesRequested()
        }
        SettingsButton {
            page: devicePanel.page; tokens: devicePanel.tokens
            text: qsTranslate("SettingsPage", "Disconnect")
            visible: devicePanel.sectionIndex === 0 && !!devicePanel.page.controller && devicePanel.page.controller.online
            onClicked: devicePanel.page.controller.disconnectDevice()
        }
    }

    ListView {
        id: deviceList
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(56, Math.min(4, count) * 56)
        clip: true
        spacing: 4
        model: devicePanel.page.controller
             ? devicePanel.page.controller.devices.filter(function(row) { return devicePanel.sectionIndex !== 0 || row.paired === true })
             : []

        delegate: ItemDelegate {
            id: deviceRow
            required property var modelData
            width: deviceList.width
            height: 52
            Accessible.name: qsTranslate("SettingsPage", "Connect to %1").arg(modelData.name || qsTranslate("SettingsPage", "Android device"))
            onClicked: devicePanel.page.controller.connectDevice(modelData.url)

            background: Rectangle {
                radius: devicePanel.tokens.radius
                color: deviceRow.hovered ? devicePanel.tokens.hover : devicePanel.tokens.selected
                border.width: deviceRow.visualFocus ? 1 : 0
                border.color: devicePanel.page.accent
            }

            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: Icons.glyph("smartphone")
                    font.family: devicePanel.iconFontFamily
                    font.pixelSize: 22
                    color: devicePanel.page.accent
                }
                Label {
                    text: deviceRow.modelData.name || qsTranslate("SettingsPage", "Android device")
                    textFormat: Text.PlainText
                    color: devicePanel.page.textColor
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                SettingsButton {
                    page: devicePanel.page; tokens: devicePanel.tokens
                    visible: deviceRow.modelData.paired === true
                    text: Icons.glyph("unlink")
                    font.family: devicePanel.iconFontFamily
                    implicitWidth: 36
                    Accessible.name: qsTranslate("SettingsPage", "Forget device")
                    hint: qsTranslate("SettingsPage", "Forget device")
                    onClicked: devicePanel.page.forgetDeviceRequested(deviceRow.modelData.url)
                }
                Text {
                    text: Icons.glyph("chevron-right")
                    font.family: devicePanel.iconFontFamily
                    font.pixelSize: 18
                    color: devicePanel.tokens.secondaryText
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: deviceList.count === 0
            text: qsTranslate("SettingsPage", "No devices")
            color: devicePanel.tokens.secondaryText
        }
    }
}
