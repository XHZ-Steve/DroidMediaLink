pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Icons.js" as Icons
import "../components/Motion.js" as Motion

Menu {
    id: coverMenu
    objectName: "coverContextMenu"
    required property var tokens
    required property Item overlayRoot
    property Item materialSource: null
    property string iconFontFamily: ""
    property color foreground: tokens.text
    property color backgroundColor: tokens.base
    property bool light: false
    property bool liquid: true
    property bool highContrast: false
    property bool motion: true
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property var popupMaterial: ({})
    property bool hasArtwork: false

    signal viewRequested()
    signal saveRequested()

    function duration(ms) {
        return motion ? Motion.duration(ms, interfaceMotionRate) : 0
    }

    function showAt(target, px, py) {
        if (!target || !overlayRoot) return
        const mapped = target.mapToItem(overlayRoot, px, py)
        const flipX = mapped.x + implicitWidth > overlayRoot.width - 12
        const flipY = mapped.y + implicitHeight > overlayRoot.height - 12
        transformOrigin = flipX ? (flipY ? Item.BottomRight : Item.TopRight) : (flipY ? Item.BottomLeft : Item.TopLeft)
        popup(target, px, py)
    }

    component CoverMenuItem: MenuItem {
        id: menuItem
        property string iconName: ""
        implicitWidth: Math.max(168, contentItem.implicitWidth + leftPadding + rightPadding)
        implicitHeight: 36
        width: coverMenu.availableWidth
        leftPadding: 10
        rightPadding: 12
        spacing: 10
        hoverEnabled: true

        background: Rectangle {
            radius: 8
            color: menuItem.down ? coverMenu.tokens.pressed
                 : (menuItem.highlighted || menuItem.hovered) ? coverMenu.tokens.hover
                 : "transparent"
            Behavior on color { ColorAnimation { duration: coverMenu.tokens.fast } }
        }

        contentItem: RowLayout {
            spacing: 10
            Text {
                text: menuItem.iconName ? Icons.glyph(menuItem.iconName) : ""
                font.family: coverMenu.iconFontFamily
                font.pixelSize: 16
                color: coverMenu.foreground
                opacity: menuItem.enabled ? 0.9 : 0.35
                verticalAlignment: Text.AlignVCenter
            }
            Label {
                Layout.fillWidth: true
                text: menuItem.text
                textFormat: Text.PlainText
                color: coverMenu.foreground
                opacity: menuItem.enabled ? 1 : 0.35
                font.family: coverMenu.tokens.family
                font.pixelSize: coverMenu.tokens.body
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    popupType: Popup.Item
    padding: 6
    implicitWidth: Math.max(180, Math.max(viewCoverItem.implicitWidth, saveCoverItem.implicitWidth) + leftPadding + rightPadding)
    transformOrigin: Item.TopLeft

    enter: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"; from: 0; to: 1
                duration: coverMenu.duration(160)
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized
            }
            NumberAnimation {
                property: "scale"; from: 0.96; to: 1
                duration: coverMenu.duration(160)
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized
            }
        }
    }

    exit: Transition {
        NumberAnimation {
            property: "opacity"; from: 1; to: 0
            duration: coverMenu.duration(110)
            easing.type: Easing.OutCubic
        }
    }

    background: GlassMaterial {
        sourceItem: coverMenu.materialSource
        configuration: coverMenu.popupMaterial
        glassEnabled: coverMenu.liquid
        active: coverMenu.visible
        dark: !coverMenu.light
        backdropColor: coverMenu.backgroundColor
        fallbackColor: coverMenu.tokens.elevated
        tintColor: coverMenu.tokens.elevated
        cornerRadius: coverMenu.tokens.floatingRadius
        motion: coverMenu.motion
        motionRate: coverMenu.glassMotionRate
        increasedContrast: coverMenu.highContrast ? 1 : 0
    }

    CoverMenuItem {
        id: viewCoverItem
        objectName: "viewCoverMenuItem"
        text: qsTranslate("Main", "View cover")
        iconName: "maximize-2"
        enabled: coverMenu.hasArtwork
        onTriggered: coverMenu.viewRequested()
    }

    CoverMenuItem {
        id: saveCoverItem
        objectName: "saveCoverMenuItem"
        text: qsTranslate("Main", "Save cover")
        iconName: "download"
        enabled: coverMenu.hasArtwork
        onTriggered: coverMenu.saveRequested()
    }
}
