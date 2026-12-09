pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components/Icons.js" as Icons

ColumnLayout {
    id: subgroup
    required property var page
    required property var tokens
    required property int groupIndex
    required property int sectionIndex
    required property var subgroupData
    required property real sectionHeaderHeight
    property string iconFontFamily: ""

    property bool collapsed: page.subgroupCollapsed(groupIndex, sectionIndex, subgroupData.key)
    readonly property real stickyHeaderHeight: subgroupBar.height
    readonly property real pinnedOffset: visible && subgroupBody.reveal > 0 ? page.pinOffset(subgroup, subgroupBar, sectionHeaderHeight) : 0
    property bool expandedOnce: false
    readonly property bool rowsLoaded: !collapsed || expandedOnce

    Component.onCompleted: if (!collapsed) expandedOnce = true
    onCollapsedChanged: if (!collapsed) expandedOnce = true

    objectName: "subgroup-" + groupIndex + "/" + sectionIndex + "/" + subgroupData.key
    Layout.fillWidth: true
    spacing: 2

    Item {
        id: subgroupBar
        Layout.fillWidth: true
        implicitHeight: 36
        z: 2
        transform: Translate { y: subgroup.pinnedOffset }

        PinnedHeaderGlass {
            page: subgroup.page
            tokens: subgroup.tokens
            pinnedOffset: subgroup.pinnedOffset
        }

        SettingsButton {
            id: subgroupHeading
            page: subgroup.page
            tokens: subgroup.tokens
            objectName: "subgroup-heading-" + subgroup.groupIndex + "/" + subgroup.sectionIndex + "/" + subgroup.subgroupData.key
            anchors.fill: parent
            text: subgroup.subgroupData.label
            implicitHeight: 36
            Accessible.description: subgroup.collapsed ? qsTranslate("SettingsPage", "Collapsed") : qsTranslate("SettingsPage", "Expanded")
            onClicked: {
                if (!subgroup.collapsed) subgroup.page.scrollForCollapse(subgroup, subgroupBar, subgroup.sectionHeaderHeight, subgroupBody.height, subgroup.pinnedOffset > 0)
                subgroup.page.setSubgroupExpanded(subgroup.groupIndex, subgroup.sectionIndex, subgroup.subgroupData.key, subgroup.collapsed)
            }
            contentItem: RowLayout {
                Label {
                    Layout.fillWidth: true
                    text: subgroupHeading.text
                    textFormat: Text.PlainText
                    color: subgroup.tokens.secondaryText
                    font.family: subgroup.tokens.family
                    font.pixelSize: subgroup.tokens.body
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    text: Icons.glyph("chevron-down")
                    font.family: subgroup.iconFontFamily
                    font.pixelSize: 14
                    color: subgroup.tokens.secondaryText
                    rotation: subgroup.collapsed ? -90 : 0
                    Behavior on rotation { NumberAnimation { duration: subgroup.tokens.fast } }
                }
            }
        }
    }

    Item {
        id: subgroupBody
        Layout.fillWidth: true
        property real reveal: subgroup.collapsed ? 0 : 1
        implicitHeight: subgroupRows.implicitHeight * reveal
        opacity: reveal
        visible: reveal > 0
        clip: reveal < 1
        onRevealChanged: if (reveal === 1 && subgroup.page.highlightedKey) subgroup.page.scheduleJump()
        Behavior on reveal { NumberAnimation { duration: subgroup.tokens.fast; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: subgroupRows
            x: 14
            width: Math.max(0, parent.width - 14)
            height: implicitHeight
            spacing: 3
            Repeater {
                model: subgroup.rowsLoaded
                     ? subgroup.page.rowsFor(subgroup.groupIndex, subgroup.sectionIndex).filter(function(row) { return row.subgroup === subgroup.subgroupData.key })
                     : []
                SettingsRow {
                    required property var modelData
                    page: subgroup.page
                    tokens: subgroup.tokens
                    iconFontFamily: subgroup.iconFontFamily
                    descriptor: modelData
                    sectionIndex: subgroup.sectionIndex
                }
            }
        }
    }
}
