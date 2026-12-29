pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../home"

Window {
    id: trayWindow
    objectName: "tray"
    required property var controller
    required property var tokens
    property string iconFontFamily: ""
    property bool light: false
    property bool liquid: true
    property bool motion: true
    property real glass: 0.16
    property bool waterPlayStyle: false
    property bool desktopLyricsRequested: false
    property bool desktopClickThrough: false
    property bool floatingVisible: false
    property bool taskbarCapsuleEnabled: false
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property real backgroundMotionRate: 1
    property int backgroundTransitionDuration: 900
    property var backgroundMaterial: ({})
    property var popupMaterial: ({})
    property var dockMaterial: ({})
    property color backgroundColor: tokens.base
    property color foreground: tokens.text
    property color muted: tokens.secondaryText
    property color accent: tokens.accent

    signal openMainRequested()
    signal openSettingsRequested()
    signal toggleDesktopLyricsRequested()
    signal toggleFloatingRequested()
    signal toggleTaskbarCapsuleRequested()
    signal editDesktopLyricsRequested()

    function supports(cmd) {
        return controller && controller.online && controller.commands.indexOf(cmd) >= 0
    }

    function toggleAt(px, py) {
        if (visible) {
            hide()
            return
        }
        x = px
        y = py
        show()
        trayBackdrop.followPalette = true
        raise()
        requestActivate()
        trayFocusGuard.restart()
    }

    width: 320
    height: 364
    visible: false
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    transientParent: null

    onVisibleChanged: if (!visible) trayBackdrop.holdPalette()
    onActiveChanged: if (visible && !active) trayFocusGuard.restart()

    Timer {
        id: trayFocusGuard
        interval: 180
        onTriggered: if (trayWindow.visible && !trayWindow.active) trayWindow.hide()
    }

    Shortcut {
        sequence: "Escape"
        enabled: trayWindow.visible
        onActivated: trayWindow.hide()
    }

    AmbientField {
        id: trayBackdrop
        anchors.fill: parent
        visible: false
        property bool followPalette: true
        property color heldPrimary: trayWindow.controller.ambientPrimary
        property color heldSecondary: trayWindow.controller.ambientSecondary
        property color heldAccent: trayWindow.controller.ambientAccent
        property color heldDeep: trayWindow.controller.ambientDeep
        property real heldMonochrome: trayWindow.controller.ambientMonochromeStrength
        primary: followPalette ? trayWindow.controller.ambientPrimary : heldPrimary
        secondary: followPalette ? trayWindow.controller.ambientSecondary : heldSecondary
        accent: followPalette ? trayWindow.controller.ambientAccent : heldAccent
        deep: followPalette ? trayWindow.controller.ambientDeep : heldDeep
        monochromeStrength: followPalette ? trayWindow.controller.ambientMonochromeStrength : heldMonochrome
        configuration: trayWindow.backgroundMaterial
        light: trayWindow.light
        motion: trayWindow.motion
        motionRate: trayWindow.backgroundMotionRate
        transitionDuration: trayWindow.backgroundTransitionDuration
        active: trayWindow.visible

        function holdPalette() {
            heldPrimary = primaryColor
            heldSecondary = secondaryColor
            heldAccent = accentColor
            heldDeep = baseColor
            heldMonochrome = monochromeAmount
            followPalette = false
        }
    }

    GlassMaterial {
        configuration: trayWindow.popupMaterial
        motion: trayWindow.motion
        motionRate: trayWindow.glassMotionRate
        anchors.fill: parent
        anchors.margins: 1
        sourceItem: trayBackdrop
        glassEnabled: trayWindow.liquid
        cornerRadius: trayWindow.tokens.trayRadius
        active: trayWindow.visible
        dark: !trayWindow.light
        backdropColor: trayWindow.backgroundColor
        tintColor: trayWindow.tokens.elevated
        tintStrength: trayWindow.light ? 0.10 + trayWindow.glass * 0.44 : 0.04 + trayWindow.glass * 0.25
        fallbackColor: trayWindow.tokens.elevated

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 6

            Label {
                textFormat: Text.PlainText
                color: trayWindow.muted
                font.pixelSize: trayWindow.tokens.caption
                text: trayWindow.controller.status
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Image {
                    source: trayWindow.controller.artwork
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    fillMode: Image.PreserveAspectFit
                    visible: trayWindow.controller.artwork.length > 0
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        textFormat: Text.PlainText
                        text: trayWindow.controller.title || qsTranslate("Main", "No media")
                        color: trayWindow.foreground
                        font.pixelSize: 17
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Label {
                        textFormat: Text.PlainText
                        color: trayWindow.muted
                        font.pixelSize: trayWindow.tokens.caption
                        text: trayWindow.controller.artist
                        visible: text.length > 0
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: 46

                TransportControls {
                    compact: true
                    anchors.centerIn: parent
                    controller: trayWindow.controller
                    tokens: trayWindow.tokens
                    iconFontFamily: trayWindow.iconFontFamily
                    backdrop: trayBackdrop
                    water: trayWindow.waterPlayStyle
                    light: trayWindow.light
                    liquid: trayWindow.liquid
                    motion: trayWindow.motion
                    interfaceMotionRate: trayWindow.interfaceMotionRate
                    glassMotionRate: trayWindow.glassMotionRate
                    dockMaterial: trayWindow.dockMaterial
                    backgroundColor: trayWindow.backgroundColor
                    foreground: trayWindow.foreground
                    accent: trayWindow.accent
                }

                ActionButton {
                    id: trayFavoriteButton
                    objectName: "trayFavoriteButton"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: trayWindow.supports("favorite")
                    implicitWidth: 34
                    implicitHeight: 34
                    padding: 0
                    tokens: trayWindow.tokens
                    iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground
                    accent: trayWindow.accent
                    light: trayWindow.light
                    liquid: trayWindow.liquid
                    motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate
                    hintSource: trayBackdrop
                    checked: trayWindow.controller.favoriteKnown && trayWindow.controller.favorited
                    text: trayWindow.controller.favoriteKnown && trayWindow.controller.favorited
                        ? qsTranslate("Main", "Remove from favorites")
                        : qsTranslate("Main", "Add to favorites")
                    contentItem: Item {
                        implicitWidth: 17
                        implicitHeight: 17
                        Image {
                            anchors.centerIn: parent
                            width: 17
                            height: 17
                            fillMode: Image.PreserveAspectFit
                            sourceSize: Qt.size(34, 34)
                            smooth: true
                            readonly property string col: encodeURIComponent(trayWindow.light ? trayWindow.foreground.toString() : "#FFFFFF")
                            source: trayFavoriteButton.checked
                                ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='" + col + "'/></svg>"
                                : "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='none' stroke='" + col + "' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/></svg>"
                        }
                    }
                    onClicked: {
                        if (trayWindow.controller.favoritePending) return
                        trayWindow.controller.command(
                            "favorite",
                            trayWindow.controller.favoriteKnown && trayWindow.controller.favorited ? 0 : 1
                        )
                    }
                }
            }

            TrackSlider {
                id: traySlider
                property real pendingSeekValue: 0
                property bool seekActive: false
                Layout.fillWidth: true
                implicitHeight: 20
                tokens: trayWindow.tokens
                foreground: trayWindow.foreground
                accent: trayWindow.accent
                light: trayWindow.light
                motion: trayWindow.motion
                from: 0
                to: Math.max(1, trayWindow.controller.duration)
                enabled: trayWindow.supports("seek")
                Accessible.name: qsTranslate("Main", "Playback position")
                Binding on value {
                    when: !traySlider.pressed && !traySlider.seekActive
                    value: trayWindow.controller.position
                    restoreMode: Binding.RestoreNone
                }
                onPressedChanged: {
                    if (pressed) {
                        seekActive = true
                        pendingSeekValue = value
                    } else if (seekActive) {
                        const target = pendingSeekValue
                        trayWindow.controller.command("seek", target)
                        seekActive = false
                    }
                }
                onMoved: {
                    if (pressed) pendingSeekValue = value
                    else trayWindow.controller.command("seek", value)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: qsTranslate("Main", "Open window")
                    implicitHeight: 34
                    onClicked: { trayWindow.hide(); trayWindow.openMainRequested() }
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: qsTranslate("Main", "Settings")
                    iconName: "settings"
                    implicitHeight: 34
                    onClicked: { trayWindow.hide(); trayWindow.openSettingsRequested() }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: qsTranslate("Main", "Desktop lyrics")
                    implicitHeight: 34
                    checked: trayWindow.desktopLyricsRequested
                    onClicked: trayWindow.toggleDesktopLyricsRequested()
                }
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: qsTranslate("Main", "Floating player")
                    implicitHeight: 34
                    checked: trayWindow.floatingVisible
                    onClicked: trayWindow.toggleFloatingRequested()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: qsTranslate("Main", "Taskbar capsule")
                    implicitHeight: 34
                    checked: trayWindow.taskbarCapsuleEnabled
                    onClicked: trayWindow.toggleTaskbarCapsuleRequested()
                }
                Item { Layout.fillWidth: true }
            }

            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: trayWindow.desktopClickThrough
                        ? qsTranslate("Main", "Unlock lyrics")
                        : qsTranslate("Main", "Lock lyrics")
                    visible: trayWindow.desktopLyricsRequested
                    implicitHeight: 32
                    onClicked: trayWindow.editDesktopLyricsRequested()
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    tokens: trayWindow.tokens; iconFontFamily: trayWindow.iconFontFamily
                    foreground: trayWindow.foreground; accent: trayWindow.accent
                    light: trayWindow.light; liquid: trayWindow.liquid; motion: trayWindow.motion
                    motionRate: trayWindow.interfaceMotionRate; hintSource: trayBackdrop
                    text: qsTranslate("Main", "Quit")
                    implicitHeight: 32
                    onClicked: Qt.quit()
                }
            }
        }
    }
}
