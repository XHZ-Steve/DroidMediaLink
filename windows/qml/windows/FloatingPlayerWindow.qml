pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../home"

Window {
    id: floating
    objectName: "floating"
    required property var controller
    required property var tokens
    property string iconFontFamily: ""
    property bool light: false
    property bool liquid: true
    property bool highContrast: false
    property bool motion: true
    property real glass: 0.16
    property bool overlayTopmost: true
    property bool waterPlayStyle: false
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property real backgroundMotionRate: 1
    property int backgroundTransitionDuration: 900
    property var backgroundMaterial: ({})
    property var floatingMaterial: ({})
    property var dockMaterial: ({})
    property color backgroundColor: tokens.base
    property color foreground: tokens.text
    property color muted: tokens.secondaryText
    property color accent: tokens.accent

    property bool positionReady: false

    function persistPosition() {
        if (!positionReady) return
        floatingPositionSave.stop()
        const px = x, py = y
        controller.setSetting("floatX", px)
        controller.setSetting("floatY", py)
    }

    function flushPendingPosition() {
        if (floatingPositionSave.running) persistPosition()
    }

    width: 390
    height: 180
    minimumWidth: 280
    minimumHeight: 160
    visible: false
    title: qsTranslate("Main", "Floating player")
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.NoDropShadowWindowHint | (overlayTopmost ? Qt.WindowStaysOnTopHint : 0)

    Component.onCompleted: {
        x = Number(controller.setting("floatX", 100))
        y = Number(controller.setting("floatY", 100))
        positionReady = true
    }

    onVisibleChanged: {
        if (!visible && floatingPositionSave.running) persistPosition()
    }
    onXChanged: if (positionReady && visible) floatingPositionSave.restart()
    onYChanged: if (positionReady && visible) floatingPositionSave.restart()

    Timer {
        id: floatingPositionSave
        interval: 350
        onTriggered: if (!floatingDrag.pressed) floating.persistPosition(); else restart()
    }

    AmbientField {
        id: floatingBackdrop
        anchors.fill: parent
        visible: false
        monochromeStrength: floating.controller.ambientMonochromeStrength
        primary: floating.controller.ambientPrimary
        secondary: floating.controller.ambientSecondary
        accent: floating.controller.ambientAccent
        deep: floating.controller.ambientDeep
        configuration: floating.backgroundMaterial
        light: floating.light
        motion: floating.motion
        motionRate: floating.backgroundMotionRate
        transitionDuration: floating.backgroundTransitionDuration
        active: floating.visible && floating.active && floating.visibility !== Window.Minimized
    }

    GlassMaterial {
        opacity: floating.highContrast ? 1 : 0.72
        configuration: floating.floatingMaterial
        motion: floating.motion
        motionRate: floating.glassMotionRate
        anchors.fill: parent
        sourceItem: floatingBackdrop
        glassEnabled: floating.liquid
        cornerRadius: floating.tokens.floatingRadius
        active: floating.visible
        dark: !floating.light
        backdropColor: floating.backgroundColor
        tintColor: floating.tokens.elevated
        tintStrength: floating.light ? 0.10 + floating.glass * 0.44 : 0.04 + floating.glass * 0.25
        fallbackColor: floating.tokens.elevated
    }

    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 6
        anchors.rightMargin: 44
        height: 64
        z: 1
        HoverHandler { cursorShape: floatingDrag.pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor }
        MouseArea {
            id: floatingDrag
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: Qt.callLater(function() { floating.startSystemMove() })
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20

        Label {
            textFormat: Text.PlainText
            text: floating.controller.title || qsTranslate("Main", "No media")
            color: floating.foreground
            font.pixelSize: 20
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.rightMargin: 24
        }

        Label {
            textFormat: Text.PlainText
            color: floating.muted
            font.pixelSize: floating.tokens.caption
            text: floating.controller.artist
            Layout.fillWidth: true
            elide: Text.ElideRight
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: 50

            TransportControls {
                anchors.centerIn: parent
                controller: floating.controller
                tokens: floating.tokens
                iconFontFamily: floating.iconFontFamily
                backdrop: floatingBackdrop
                water: floating.waterPlayStyle
                light: floating.light
                liquid: floating.liquid
                motion: floating.motion
                interfaceMotionRate: floating.interfaceMotionRate
                glassMotionRate: floating.glassMotionRate
                dockMaterial: floating.dockMaterial
                backgroundColor: floating.backgroundColor
                foreground: floating.foreground
                accent: floating.accent
            }

            ActionButton {
                id: floatingFavoriteButton
                objectName: "floatingFavoriteButton"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: floating.controller && floating.controller.online && floating.controller.commands.indexOf("favorite") >= 0
                implicitWidth: 36
                implicitHeight: 36
                padding: 0
                tokens: floating.tokens
                iconFontFamily: floating.iconFontFamily
                foreground: floating.foreground
                accent: floating.accent
                light: floating.light
                liquid: floating.liquid
                motion: floating.motion
                motionRate: floating.interfaceMotionRate
                hintSource: floatingBackdrop
                checked: floating.controller.favoriteKnown && floating.controller.favorited
                text: floating.controller.favoriteKnown && floating.controller.favorited
                    ? qsTranslate("Main", "Remove from favorites")
                    : qsTranslate("Main", "Add to favorites")
                contentItem: Item {
                    implicitWidth: 18
                    implicitHeight: 18
                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(36, 36)
                        smooth: true
                        readonly property string col: encodeURIComponent(floating.light ? floating.foreground.toString() : "#FFFFFF")
                        source: floatingFavoriteButton.checked
                            ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='" + col + "'/></svg>"
                            : "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='none' stroke='" + col + "' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/></svg>"
                    }
                }
                onClicked: {
                    if (floating.controller.favoritePending) return
                    floating.controller.command(
                        "favorite",
                        floating.controller.favoriteKnown && floating.controller.favorited ? 0 : 1
                    )
                }
            }
        }
    }

    ActionButton {
        z: 2
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 8
        implicitWidth: 28
        implicitHeight: 28
        tokens: floating.tokens
        iconFontFamily: floating.iconFontFamily
        foreground: floating.foreground
        accent: floating.accent
        light: floating.light
        liquid: floating.liquid
        motion: floating.motion
        motionRate: floating.interfaceMotionRate
        hintSource: floatingBackdrop
        iconName: "x"
        text: qsTranslate("Main", "Close")
        onClicked: floating.hide()
    }

    Repeater {
        model: [
            Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge, Qt.BottomEdge,
            Qt.LeftEdge | Qt.TopEdge, Qt.RightEdge | Qt.TopEdge,
            Qt.LeftEdge | Qt.BottomEdge, Qt.RightEdge | Qt.BottomEdge
        ]
        MouseArea {
            required property int modelData
            z: 3
            readonly property bool atLeft: (modelData & Qt.LeftEdge) !== 0
            readonly property bool atRight: (modelData & Qt.RightEdge) !== 0
            readonly property bool atTop: (modelData & Qt.TopEdge) !== 0
            readonly property bool atBottom: (modelData & Qt.BottomEdge) !== 0
            x: atLeft ? 0 : atRight ? floating.width - 6 : 6
            y: atTop ? 0 : atBottom ? floating.height - 6 : 6
            width: atLeft || atRight ? 6 : floating.width - 12
            height: atTop || atBottom ? 6 : floating.height - 12
            cursorShape: (atLeft || atRight) && (atTop || atBottom)
                       ? (atLeft === atTop ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor)
                       : atLeft || atRight ? Qt.SizeHorCursor : Qt.SizeVerCursor
            onPressed: Qt.callLater(function() { floating.startSystemResize(modelData) })
        }
    }
}
