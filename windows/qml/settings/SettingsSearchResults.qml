pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components/Icons.js" as Icons

SettingsScroller {
    id: resultsScroll
    required property var page
    property string iconFontFamily: ""

    contentHeight: resultsColumn.height

    Column {
        id: resultsColumn
        width: resultsScroll.availableWidth - 12
        spacing: 8

        Repeater {
            model: resultsScroll.page.groupedSearchResults
            Item {
                id: searchGroup
                required property var modelData
                readonly property bool collapsed: !!resultsScroll.page.collapsedSearchGroups[modelData.key]
                width: resultsColumn.width
                height: searchGroupBody.height

                Rectangle {
                    anchors.fill: parent
                    z: -1
                    radius: 14
                    color: resultsScroll.page.groupFill
                    border.width: resultsScroll.page.groupBorder.a > 0 ? 1 : 0
                    border.color: resultsScroll.page.groupBorder
                }

                Column {
                    id: searchGroupBody
                    width: parent.width
                    bottomPadding: 5

                    SettingsButton {
                        id: searchHeading
                        page: resultsScroll.page
                        tokens: resultsScroll.tokens
                        objectName: "search-group-" + searchGroup.modelData.key
                        width: parent.width
                        text: searchGroup.modelData.label
                        Accessible.description: searchGroup.collapsed ? qsTranslate("SettingsPage", "Collapsed") : qsTranslate("SettingsPage", "Expanded")
                        onClicked: {
                            const state = Object.assign({}, resultsScroll.page.collapsedSearchGroups)
                            state[searchGroup.modelData.key] = !searchGroup.collapsed
                            resultsScroll.page.collapsedSearchGroups = state
                        }
                        contentItem: RowLayout {
                            Label {
                                Layout.fillWidth: true
                                text: searchHeading.text
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: resultsScroll.page.textColor
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: Icons.glyph("chevron-down")
                                font.family: resultsScroll.iconFontFamily
                                color: resultsScroll.tokens.secondaryText
                                rotation: searchGroup.collapsed ? -90 : 0
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        property real reveal: searchGroup.collapsed ? 0 : 1
                        height: hits.height * reveal
                        opacity: reveal
                        visible: reveal > 0
                        clip: reveal < 1
                        Behavior on reveal { NumberAnimation { duration: resultsScroll.tokens.fast; easing.type: Easing.OutCubic } }

                        Column {
                            id: hits
                            x: 10
                            width: Math.max(0, parent.width - 20)
                            Repeater {
                                model: searchGroup.modelData.rows
                                ItemDelegate {
                                    id: searchHit
                                    required property var modelData
                                    width: hits.width
                                    height: 38
                                    objectName: "search-" + modelData.key
                                    Accessible.name: modelData.label
                                    onClicked: resultsScroll.page.jumpTo(modelData)
                                    contentItem: Label {
                                        text: searchHit.modelData.label
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: resultsScroll.page.textColor
                                        font.pixelSize: resultsScroll.tokens.body
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    background: Rectangle {
                                        radius: resultsScroll.tokens.radius
                                        color: searchHit.hovered ? resultsScroll.tokens.hover : "transparent"
                                        border.width: searchHit.visualFocus ? 1 : 0
                                        border.color: resultsScroll.page.accent
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Label {
            visible: resultsScroll.page.searchResults.length === 0
            text: qsTranslate("SettingsPage", "No matching settings")
            color: resultsScroll.tokens.secondaryText
            padding: 12
        }
    }
}
