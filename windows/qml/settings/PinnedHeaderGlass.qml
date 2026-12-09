pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

Loader {
    id: pinnedGlass
    required property var page
    required property var tokens
    required property real pinnedOffset

    anchors.fill: parent
    active: page.visible && pinnedOffset > 0

    sourceComponent: Item {
        id: frost
        clip: true
        readonly property int bleed: 18
        readonly property bool blurEnabled: pinnedGlass.page.materialSource !== null && !pinnedGlass.page.highContrast && GraphicsInfo.api !== GraphicsInfo.Software

        Rectangle {
            anchors.fill: parent
            color: pinnedGlass.tokens.elevated
        }

        ShaderEffectSource {
            id: sample
            visible: false
            sourceItem: frost.blurEnabled ? pinnedGlass.page.materialSource : null
            sourceRect: {
                pinnedGlass.page.scrollContentY
                pinnedGlass.pinnedOffset
                pinnedGlass.page.categoryOffsetY
                pinnedGlass.page.y
                return sourceItem
                     ? pinnedGlass.mapToItem(sourceItem, Qt.rect(-frost.bleed, -frost.bleed, frost.width + 2 * frost.bleed, frost.height + 2 * frost.bleed))
                     : Qt.rect(0, 0, 0, 0)
            }
        }

        MultiEffect {
            anchors.fill: parent
            anchors.margins: -frost.bleed
            visible: frost.blurEnabled
            source: sample
            blurEnabled: true
            blurMax: 28
            blur: 0.95
            autoPaddingEnabled: false
        }

        Rectangle {
            anchors.fill: parent
            color: pinnedGlass.page.groupFill
        }
    }
}
