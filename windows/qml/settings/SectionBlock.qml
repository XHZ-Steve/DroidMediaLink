pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components/Icons.js" as Icons

Item {
    id: sectionBlock
    required property var page
    required property var tokens
    required property int sectionIndex
    property int groupIndex: page.activeGroup
    property string iconFontFamily: ""
    property real groupReveal: 1

    property bool appearance: groupIndex === 4 && (sectionIndex === 1 || sectionIndex === 2)
    property var allRows: page.catalog.filter(function(row) { return !row.hidden && row.group === groupIndex && row.section === sectionIndex })
    property bool hasAdvanced: appearance || allRows.some(function(row) { return row.advanced })
    property bool advanced: page.advancedFor(groupIndex, sectionIndex)
    property bool collapsed: page.isCollapsed(groupIndex, sectionIndex)
    readonly property real stickyHeaderHeight: sectionBar.height
    readonly property real pinnedOffset: visible && sectionBody.reveal > 0 ? page.pinOffset(sectionBlock, sectionBar, 0) : 0
    property bool specialized: (groupIndex === 2 && sectionIndex === 0)
                            || (groupIndex === 1 && (sectionIndex === 0 || sectionIndex === 1))
                            || (groupIndex === 3 && (sectionIndex === 0 || sectionIndex === 6))
                            || appearance

    objectName: "section-" + groupIndex + "/" + sectionIndex
    Layout.fillWidth: true
    implicitHeight: sectionLayout.implicitHeight
    visible: specialized || allRows.length > 0

    readonly property real arrival: page.optionArrival(sectionBlock, groupReveal, 0.36)
    opacity: Math.min(1, arrival * 1.55)
    transform: Translate { y: page.arrivalOffset(sectionBlock.arrival, 17) }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: sectionBlock.page.groupFill
        border.width: sectionBlock.page.groupBorder.a > 0 ? 1 : 0
        border.color: sectionBlock.page.groupBorder
    }

    ColumnLayout {
        id: sectionLayout
        width: parent.width
        height: implicitHeight
        spacing: 4

        Item {
            id: sectionBar
            Layout.fillWidth: true
            Layout.topMargin: 5
            implicitHeight: 40
            z: 3
            transform: Translate { y: sectionBlock.pinnedOffset }

            PinnedHeaderGlass {
                page: sectionBlock.page
                tokens: sectionBlock.tokens
                pinnedOffset: sectionBlock.pinnedOffset
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 2

                SettingsButton {
                    id: sectionHeading
                    page: sectionBlock.page
                    tokens: sectionBlock.tokens
                    objectName: "section-heading-" + sectionBlock.groupIndex + "/" + sectionBlock.sectionIndex
                    Layout.fillWidth: true
                    text: sectionBlock.page.sectionTitle(sectionBlock.groupIndex, sectionBlock.sectionIndex)
                    implicitHeight: 40
                    Accessible.description: sectionBlock.collapsed ? qsTranslate("SettingsPage", "Collapsed") : qsTranslate("SettingsPage", "Expanded")
                    onClicked: {
                        if (!sectionBlock.collapsed) sectionBlock.page.scrollForCollapse(sectionBlock, sectionBar, 0, sectionBody.height, sectionBlock.pinnedOffset > 0)
                        sectionBlock.page.activeSection = sectionBlock.sectionIndex
                        sectionBlock.page.setSectionExpanded(sectionBlock.groupIndex, sectionBlock.sectionIndex, sectionBlock.collapsed)
                    }
                    contentItem: RowLayout {
                        Label {
                            Layout.fillWidth: true
                            text: sectionHeading.text
                            textFormat: Text.PlainText
                            color: sectionBlock.page.textColor
                            font.family: sectionBlock.tokens.family
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            text: Icons.glyph("chevron-down")
                            font.family: sectionBlock.iconFontFamily
                            font.pixelSize: 16
                            color: sectionBlock.tokens.secondaryText
                            rotation: sectionBlock.collapsed ? -90 : 0
                            Behavior on rotation { NumberAnimation { duration: sectionBlock.tokens.fast; easing.type: Easing.OutCubic } }
                        }
                    }
                }

                SettingsButton {
                    page: sectionBlock.page
                    tokens: sectionBlock.tokens
                    text: Icons.glyph("rotate-ccw")
                    font.family: sectionBlock.iconFontFamily
                    implicitWidth: 32
                    Accessible.name: qsTranslate("SettingsPage", "Reset %1").arg(sectionBlock.page.sectionTitle(sectionBlock.groupIndex, sectionBlock.sectionIndex))
                    hint: qsTranslate("SettingsPage", "Restore group defaults")
                    onClicked: sectionBlock.page.resetSection(sectionBlock.groupIndex, sectionBlock.sectionIndex, sectionBlock.page.scopeFor(sectionBlock.sectionIndex))
                }
            }
        }

        Item {
            id: sectionBody
            Layout.fillWidth: true
            Layout.bottomMargin: 8
            property real reveal: sectionBlock.collapsed ? 0 : 1
            implicitHeight: sectionInner.implicitHeight * reveal
            opacity: reveal
            visible: reveal > 0
            clip: reveal < 1
            onRevealChanged: if (reveal === 1 && sectionBlock.page.highlightedKey) sectionBlock.page.scheduleJump()
            Behavior on reveal { NumberAnimation { duration: sectionBlock.tokens.fast; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: sectionInner
                x: 16
                width: Math.max(0, parent.width - 28)
                height: implicitHeight
                spacing: 3

                Loader {
                    Layout.fillWidth: true
                    active: sectionBlock.groupIndex === 1 && (sectionBlock.sectionIndex === 0 || sectionBlock.sectionIndex === 1)
                    sourceComponent: DevicePanel {
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        sectionIndex: sectionBlock.sectionIndex
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    active: sectionBlock.groupIndex === 3 && sectionBlock.sectionIndex === 0
                    sourceComponent: ProviderPanel {
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    active: sectionBlock.groupIndex === 2 && sectionBlock.sectionIndex === 0
                    sourceComponent: ProviderPanel {
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        covers: true
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    active: (sectionBlock.groupIndex === 3 && sectionBlock.sectionIndex === 6) || (sectionBlock.groupIndex === 4 && sectionBlock.sectionIndex === 0)
                    sourceComponent: LyricPresetsPanel {
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        appearance: sectionBlock.groupIndex === 4
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    active: sectionBlock.appearance
                    sourceComponent: AppearancePanel {
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        sectionIndex: sectionBlock.sectionIndex
                    }
                }

                Repeater {
                    model: sectionBlock.page.rowsFor(sectionBlock.groupIndex, sectionBlock.sectionIndex).filter(function(row) { return !row.subgroup })
                    SettingsRow {
                        required property var modelData
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        descriptor: modelData
                        sectionIndex: sectionBlock.sectionIndex
                    }
                }

                Repeater {
                    model: sectionBlock.page.subgroupsFor(sectionBlock.groupIndex, sectionBlock.sectionIndex)
                    LyricSubgroup {
                        required property var modelData
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        groupIndex: sectionBlock.groupIndex
                        sectionIndex: sectionBlock.sectionIndex
                        subgroupData: modelData
                        sectionHeaderHeight: sectionBlock.stickyHeaderHeight
                    }
                }

                Repeater {
                    model: sectionBlock.appearance ? sectionBlock.page.parameterDescriptors(sectionBlock.sectionIndex, sectionBlock.advanced) : []
                    SettingsRow {
                        required property var modelData
                        page: sectionBlock.page; tokens: sectionBlock.tokens; iconFontFamily: sectionBlock.iconFontFamily
                        descriptor: modelData
                        appearance: true
                        sectionIndex: sectionBlock.sectionIndex
                        scope: sectionBlock.page.scopeFor(sectionBlock.sectionIndex)
                    }
                }

                RowLayout {
                    visible: sectionBlock.hasAdvanced
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    SettingsButton {
                        page: sectionBlock.page; tokens: sectionBlock.tokens
                        objectName: "advancedOptions-" + sectionBlock.groupIndex + "/" + sectionBlock.sectionIndex
                        text: sectionBlock.advanced
                            ? qsTranslate("SettingsPage", "Hide advanced options")
                            : qsTranslate("SettingsPage", "Show advanced options")
                        checked: sectionBlock.advanced
                        onClicked: {
                            sectionBlock.page.activeSection = sectionBlock.sectionIndex
                            sectionBlock.page.setAdvanced(sectionBlock.groupIndex, sectionBlock.sectionIndex, !sectionBlock.advanced)
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }
    }
}
