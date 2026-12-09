pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import DroidMediaLink 1.0 as NativeFrame

import "components"
import "home"
import "settings"
import "windows"
import "components/Motion.js" as Motion

ApplicationWindow {
    id: root
    width: 1120; height: 760; minimumWidth: 560; minimumHeight: 520
    visible: false; title: "DroidMediaLink"
    color: "transparent"

    readonly property real backgroundOpacity: highContrast ? 1 : pref("home/windowBackgroundOpacity", 1)
    readonly property real contentScale: pref("home/proportionalScaling", false) ? Math.max(0.64, Math.min(2, Math.min(width / 1120, height / 760))) : 1
    property bool highContrast: false
    property color bg: highContrast ? nativePalette.window : design.base
    property color fg: highContrast ? nativePalette.windowText : design.text
    property color muted: design.secondaryText
    property color accent: backend.accent || "#b7d9c6"
    property bool liquidStyle: !highContrast && root.pref("appearance/style", "liquid") === "liquid"
    property real glass: root.pref("glass", 0.16)
    property int lyricSize: root.pref("lyricSize", 32)
    property bool light: highContrast ? nativePalette.window.hslLightness > 0.5 : root.pref("light", false)
    property bool motion: root.pref("motion", true)
    property bool showLyrics: root.pref("showLyrics", true)
    property int page: 0
    property bool desktopClickThrough: root.pref("desktopClickThrough", false)
    property bool overlayTopmost: root.pref("overlayTopmost", true)
    property int settingsRevision: 0
    property bool autoHideControls: root.pref("window/autoHideControls", true)
    property bool chromeRevealed: !autoHideControls || mainChrome.pointerInTitleBar || minimizeControl.visualFocus || maximizeControl.visualFocus || closeControl.visualFocus
    property bool gearRevealed: !autoHideControls || mainChrome.pointerNearControls || settingsGear.hovered || settingsGear.visualFocus
    property real drawerProgress: 0
    readonly property real stageProgress: drawerProgress
    property bool changingPage: false
    property bool restoreMaximizedAfterFullscreen: false
    property bool wide: width >= 940 && width / height > 1.2
    property int canvasMargin: Math.round(Math.max(28, Math.min(64, width / contentScale * 0.055)))

    font.family: design.family
    font.pixelSize: design.body
    palette.window: bg; palette.windowText: fg; palette.text: fg
    palette.base: design.surface
    palette.button: design.surface
    palette.buttonText: fg; palette.highlight: accent; palette.highlightedText: design.accentText

    function pref(key, fallback) { var revision = root.settingsRevision; return backend.setting(key, fallback) }
    function motionRate(scope) { return Motion.rate(backend, settingsRevision, scope) }
    function duration(ms, scope) { return motion ? Motion.duration(ms, motionRate(scope)) : 0 }
    function material(scope) { var revision = root.settingsRevision; return backend.appearanceConfig(scope) }
    function stage(start, end) { return Math.max(0, Math.min(1, (stageProgress - start) / (end - start))) }
    function fall(start, end) { return Math.pow(stage(start, end), 2.45) * (height + 28) / contentScale }
    function save(key, value) { backend.setSetting(key, value) }
    function supports(cmd) { return backend.online && backend.commands.indexOf(cmd) >= 0 }

    function updateUiVisibility() {
        backend.setUiVisible((root.visible && root.visibility !== Window.Minimized) || desktop.visible || floating.visible || trayWindow.visible || taskbarCapsule.visible)
    }

    function toggleFullscreen() {
        if (visibility === Window.FullScreen) {
            if (restoreMaximizedAfterFullscreen) showMaximized(); else showNormal()
        } else {
            restoreMaximizedAfterFullscreen = visibility === Window.Maximized
            showFullScreen()
        }
    }

    function changePage(next) {
        if (next === page) return
        const from = stageProgress
        if (page === 2) settingsPage.rememberPosition()
        if (next === 2 && volumePopup.visible) volumePopup.close()
        pageMotion.stop()
        changingPage = true
        page = next
        changingPage = false
        const target = next === 2 ? 1 : 0
        if (!motion || !visible) { drawerProgress = target; return }
        drawerProgress = from
        pageMotion.from = from
        pageMotion.to = target
        pageMotion.duration = root.duration(Math.max(80, 720 * Math.abs(target - from)), "settings")
        pageMotion.start()
    }

    function openSettings(group, section) {
        if (group === undefined) settingsPage.prepare(settingsPage.activeGroup)
        else { settingsPage.prepare(group); settingsPage.navigate(group, section === undefined ? 0 : section) }
        root.changePage(2)
    }

    function toggleSettings() { if (page === 2) changePage(0); else openSettings() }
    function showTrayMenu(px, py) { trayWindow.toggleAt(px, py) }

    onPageChanged: {
        if (page === 1) openSettings(1, 0)
        else if (!changingPage) drawerProgress = page === 2 ? 1 : 0
    }
    onVisibleChanged: updateUiVisibility()
    onVisibilityChanged: updateUiVisibility()
    onClosing: function(close) { if (root.pref("closeToTray", true)) { close.accepted = false; hide() } else Qt.quit() }

    FontLoader { id: lucide; source: "qrc:/icons/lucide.ttf" }
    SystemPalette { id: nativePalette; colorGroup: SystemPalette.Active }
    DesignTokens { id: design; light: root.light; motion: root.motion; motionRate: root.motionRate("interface"); accent: root.accent }

    Rectangle {
        anchors.fill: parent
        color: root.bg
        opacity: root.backgroundOpacity
        visible: root.highContrast || GraphicsInfo.api === GraphicsInfo.Software
    }

    AmbientField {
        id: ambient
        anchors.fill: parent
        visible: !root.highContrast
        opacity: root.backgroundOpacity
        monochromeStrength: backend.ambientMonochromeStrength
        primary: backend.ambientPrimary
        secondary: backend.ambientSecondary
        accent: backend.ambientAccent
        deep: backend.ambientDeep
        configuration: root.material("background")
        light: root.light
        motion: root.motion
        motionRate: root.motionRate("background")
        transitionDuration: root.duration(900, "background")
        active: root.visible && root.active && root.visibility !== Window.Minimized
    }

    Item {
        id: homeStage
        anchors.fill: parent
        visible: root.page === 0 || root.stageProgress < 0.88
        layer.enabled: visible && root.stageProgress > 0 && GraphicsInfo.api !== GraphicsInfo.Software && !root.highContrast
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 32
            blur: {
                const progress = root.stage(0, 0.86)
                return progress * progress * (3 - 2 * progress) * 0.72
            }
            autoPaddingEnabled: false
        }

        ColumnLayout {
            id: canvasLayout
            readonly property real topInset: Math.max(40, root.canvasMargin)
            readonly property real bottomInset: Math.max(28, root.canvasMargin * 0.65)
            x: root.canvasMargin * root.contentScale
            y: topInset * root.contentScale
            width: root.width / root.contentScale - 2 * root.canvasMargin
            height: root.height / root.contentScale - topInset - bottomInset
            scale: root.contentScale
            transformOrigin: Item.TopLeft
            spacing: 28

            NowPlayingCanvas {
                id: homePage
                Layout.fillWidth: true
                Layout.fillHeight: true
                controller: backend
                settingsRevision: root.settingsRevision
                rasterScale: root.contentScale
                hintSource: ambient
                liquidHints: root.liquidStyle
                artworkDeparture: root.fall(0.015, 0.64)
                metadataDeparture: root.fall(0.06, 0.68)
                lyricsDeparture: root.fall(0.10, 0.72)
                artworkHidden: coverViewer.visible
                light: root.light
                motion: root.motion
                lyricsEnabled: root.showLyrics
                textColor: root.fg
                secondaryColor: root.muted
                accent: root.accent
                onConnectRequested: root.openSettings(1, 0)
                onMatchRequested: mainDialogs.openMatchLyrics()
                onSeekRequested: function(position) { backend.command("seek", position) }
                onArtworkMenuRequested: function(item, x, y) { coverMenu.showAt(item, x, y) }
            }

            PlaybackDock {
                id: playbackDockHost
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(660, canvasLayout.width)
                controller: backend
                tokens: design
                iconFontFamily: lucide.name
                materialSource: ambient
                dockMaterial: root.material("dock")
                capsule: root.pref("dock/shape", "rounded") === "capsule"
                water: root.pref("dock/playStyle", "solid") === "water" && !root.highContrast
                light: root.light
                liquid: root.liquidStyle
                motion: root.motion
                glass: root.glass
                rasterScale: root.contentScale
                departureOffset: root.fall(0, 0.48)
                interfaceMotionRate: root.motionRate("interface")
                glassMotionRate: root.motionRate("glass")
                backgroundColor: root.bg
                foreground: root.fg
                muted: root.muted
                accent: root.accent
                desktopLyricsChecked: desktop.requestedVisible
                windowActive: root.visible && root.visibility !== Window.Minimized
                onDesktopLyricsToggled: desktop.toggleRequested()
                onVolumeHoverChanged: function(hovered) {
                    if (hovered) { volumePopup.cancelDismiss(); if (!volumePopup.visible) volumePopup.open() }
                    else volumePopup.scheduleDismiss()
                }
                onVolumeClicked: {
                    volumePopup.pinned = !volumePopup.pinned
                    if (volumePopup.pinned) volumePopup.open(); else volumePopup.close()
                }
            }
        }
    }

    SettingsPage {
        id: settingsPage
        objectName: "settingsPage"
        highContrast: root.highContrast
        materialSource: ambient
        controller: backend
        settingsRevision: root.settingsRevision
        light: root.light
        motion: root.motion
        accent: root.accent
        textColor: root.fg
        rasterScale: root.contentScale
        x: canvasLayout.x
        width: canvasLayout.width
        height: root.height / root.contentScale - 80
        transformOrigin: Item.TopLeft
        scale: root.contentScale
        y: 48 * scale + (root.height - 48 * scale + 12) * Math.pow(1 - root.stage(0.32, 1), 3.5)
        entranceOffset: 22 * Math.pow(1 - root.stage(0.49, 1), 2.65)
        visible: root.page === 2 || root.stageProgress > 0.32
        onCloseRequested: root.changePage(0)
        onDesktopLyricsRequested: desktop.toggleRequested()
        onFloatingRequested: floating.visible = !floating.visible
        onImportLyricsRequested: mainDialogs.openLyricFile()
        onMatchLyricsRequested: mainDialogs.openMatchLyrics()
        onMatchCoverRequested: mainDialogs.openCoverSearch()
        onSearchDevicesRequested: mainDialogs.openDiscovery()
        onForgetDeviceRequested: function(url) { mainDialogs.openRevoke(url) }
        onActionRequested: function(key) {
            if (key === "editDesktopLyrics") desktop.editRequested()
            else if (key === "resetTaskbarCapsule") taskbarCapsule.resetPosition()
        }
    }

    NumberAnimation { id: pageMotion; target: root; property: "drawerProgress" }
    MouseArea { anchors.fill: parent; z: 20; visible: pageMotion.running; acceptedButtons: Qt.AllButtons; onWheel: function(event) { event.accepted = true } }

    CoverContextMenu {
        id: coverMenu
        tokens: design
        overlayRoot: root.contentItem
        materialSource: ambient
        iconFontFamily: lucide.name
        foreground: root.fg
        backgroundColor: root.bg
        light: root.light
        liquid: root.liquidStyle
        highContrast: root.highContrast
        motion: root.motion
        interfaceMotionRate: root.motionRate("interface")
        glassMotionRate: root.motionRate("glass")
        popupMaterial: root.material("popup")
        hasArtwork: backend.artwork.length > 0
        onViewRequested: coverViewer.open()
        onSaveRequested: mainDialogs.openCoverSave()
    }

    CoverViewerOverlay {
        id: coverViewer
        tokens: design
        overlayRoot: root.contentItem
        sourceArtworkItem: homePage.artworkItem
        artworkSource: backend.artwork
        cornerRadius: { root.settingsRevision; return Number(backend.setting("home/artworkRadius", 0)) * root.contentScale }
        motion: root.motion
        interfaceMotionRate: root.motionRate("interface")
        escapeBlocked: mainDialogs.coverSaveVisible
    }

    MainDialogs {
        id: mainDialogs
        controller: backend
        tokens: design
        overlayRoot: root.contentItem
        materialSource: ambient
        popupMaterial: root.material("popup")
        iconFontFamily: lucide.name
        light: root.light
        liquid: root.liquidStyle
        highContrast: root.highContrast
        motion: root.motion
        interfaceMotionRate: root.motionRate("interface")
        glassMotionRate: root.motionRate("glass")
        foreground: root.fg
        muted: root.muted
        accent: root.accent
    }

    VolumePopup {
        id: volumePopup
        controller: backend
        tokens: design
        anchorButton: playbackDockHost.volumeControl
        materialSource: ambient
        popupMaterial: root.material("popup")
        light: root.light
        liquid: root.liquidStyle
        motion: root.motion
        interfaceMotionRate: root.motionRate("interface")
        glassMotionRate: root.motionRate("glass")
        backgroundColor: root.bg
        foreground: root.fg
        muted: root.muted
        accent: root.accent
        volumeSupported: root.supports("volume")
    }

    FloatingPlayerWindow {
        id: floating
        controller: backend
        tokens: design
        iconFontFamily: lucide.name
        light: root.light
        liquid: root.liquidStyle
        highContrast: root.highContrast
        motion: root.motion
        glass: root.glass
        overlayTopmost: root.overlayTopmost
        waterPlayStyle: root.pref("dock/playStyle", "solid") === "water" && !root.highContrast
        interfaceMotionRate: root.motionRate("interface")
        glassMotionRate: root.motionRate("glass")
        backgroundMotionRate: root.motionRate("background")
        backgroundTransitionDuration: root.duration(900, "background")
        backgroundMaterial: root.material("background")
        floatingMaterial: root.material("floating")
        dockMaterial: root.material("dock")
        backgroundColor: root.bg
        foreground: root.fg
        muted: root.muted
        accent: root.accent
        onVisibleChanged: root.updateUiVisibility()
    }

    DesktopLyricsWindow {
        id: desktop
        foregroundFullscreen: mainChrome.foregroundFullscreen
        controller: backend
        settingsRevision: root.settingsRevision
        onSettingsRequested: {
            if (root.visibility === Window.Minimized) root.showNormal(); else root.show()
            root.raise(); root.requestActivate(); root.openSettings(3, 3)
        }
        onVisibleChanged: root.updateUiVisibility()
    }

    TaskbarCapsuleWindow {
        id: taskbarCapsule
        controller: backend
        settingsRevision: root.settingsRevision
        iconFontFamily: lucide.name
        motion: root.motion
        accent: root.accent
        onOpenMainRequested: {
            if (root.visibility === Window.Minimized) root.showNormal()
            else root.show()
            root.raise()
            root.requestActivate()
        }
        onSettingsRequested: {
            if (root.visibility === Window.Minimized) root.showNormal()
            else root.show()
            root.raise()
            root.requestActivate()
            root.openSettings(2, 4)
        }
        onVisibleChanged: root.updateUiVisibility()
    }

    TrayPopupWindow {
        id: trayWindow
        controller: backend
        tokens: design
        iconFontFamily: lucide.name
        light: root.light
        liquid: root.liquidStyle
        motion: root.motion
        glass: root.glass
        waterPlayStyle: root.pref("dock/playStyle", "solid") === "water" && !root.highContrast
        desktopLyricsRequested: desktop.requestedVisible
        desktopClickThrough: root.desktopClickThrough
        floatingVisible: floating.visible
        taskbarCapsuleEnabled: root.pref("taskbarCapsule/enabled", false) === true
        interfaceMotionRate: root.motionRate("interface")
        glassMotionRate: root.motionRate("glass")
        backgroundMotionRate: root.motionRate("background")
        backgroundTransitionDuration: root.duration(900, "background")
        backgroundMaterial: root.material("background")
        popupMaterial: root.material("popup")
        dockMaterial: root.material("dock")
        backgroundColor: root.bg
        foreground: root.fg
        muted: root.muted
        accent: root.accent
        onVisibleChanged: root.updateUiVisibility()
        onOpenMainRequested: { root.show(); root.raise(); root.requestActivate() }
        onOpenSettingsRequested: { root.openSettings(); root.show(); root.raise(); root.requestActivate() }
        onToggleDesktopLyricsRequested: desktop.toggleRequested()
        onToggleFloatingRequested: floating.visible = !floating.visible
        onToggleTaskbarCapsuleRequested: root.save("taskbarCapsule/enabled", !(root.pref("taskbarCapsule/enabled", false) === true))
        onEditDesktopLyricsRequested: { root.save("desktopClickThrough", false); desktop.editRequested() }
    }

    NativeFrame.NativeWindowController {
        id: mainChrome
        objectName: "mainChrome"
        window: root
        titleBar: titleDragRegion
        minimizeButton: minimizeControl
        maximizeButton: maximizeControl
        closeButton: closeControl
        Component.onCompleted: { setHitTestVisible(settingsGear, true); setHitTestVisible(fullscreenControl, true) }
        onAboutToQuit: floating.flushPendingPosition()
    }

    Item {
        id: titleDragRegion
        objectName: "titleDragRegion"
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 44; z: 50

        ActionButton {
            id: fullscreenControl
            objectName: "fullscreenControl"
            anchors.left: parent.left; anchors.leftMargin: 8; anchors.top: parent.top; anchors.topMargin: 4
            implicitWidth: 36; implicitHeight: 32
            tokens: design; iconFontFamily: lucide.name; foreground: root.fg; accent: root.accent
            light: root.light; liquid: root.liquidStyle; motion: root.motion
            motionRate: root.motionRate("interface"); hintSource: ambient
            visible: root.page === 0; enabled: visible
            text: root.visibility === Window.FullScreen ? qsTr("Exit fullscreen") : qsTr("Enter fullscreen")
            iconName: root.visibility === Window.FullScreen ? "minimize" : "fullscreen"
            opacity: mainChrome.pointerNearLeftControl || hovered || visualFocus ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: design.fast } }
            onClicked: root.toggleFullscreen()
        }

        RowLayout {
            id: captionControls
            anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 4; spacing: 2
            opacity: root.chromeRevealed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: design.fast } }

            WindowCaptionButton {
                id: minimizeControl; objectName: "minimizeControl"
                tokens: design; foreground: root.fg; accent: root.accent
                light: root.light; liquid: root.liquidStyle; motion: root.motion
                motionRate: root.motionRate("interface"); hintSource: ambient
                text: qsTr("Minimize"); iconName: "minus"; onClicked: mainChrome.minimize()
            }
            WindowCaptionButton {
                id: maximizeControl; objectName: "maximizeControl"
                tokens: design; foreground: root.fg; accent: root.accent
                light: root.light; liquid: root.liquidStyle; motion: root.motion
                motionRate: root.motionRate("interface"); hintSource: ambient
                text: mainChrome.maximized ? qsTr("Restore") : qsTr("Maximize")
                iconName: mainChrome.maximized ? "copy" : "square"
                onClicked: mainChrome.toggleMaximized()
            }
            WindowCaptionButton {
                id: closeControl; objectName: "closeControl"
                tokens: design; foreground: root.fg; accent: root.accent
                light: root.light; liquid: root.liquidStyle; motion: root.motion
                motionRate: root.motionRate("interface"); hintSource: ambient
                text: qsTr("Close"); iconName: "x"; onClicked: mainChrome.close()
            }
        }

        ActionButton {
            id: settingsGear
            objectName: "settingsGear"
            anchors.right: captionControls.left; anchors.rightMargin: 8; anchors.top: parent.top; anchors.topMargin: 4
            implicitHeight: 36
            tokens: design; iconFontFamily: lucide.name; foreground: root.fg; accent: root.accent
            light: root.light; liquid: root.liquidStyle; motion: root.motion
            motionRate: root.motionRate("interface"); hintSource: ambient
            text: root.page === 2 ? qsTr("Close settings") : qsTr("Settings")
            iconName: "settings"
            opacity: root.gearRevealed ? 1 : 0
            onHoveredChanged: if (hovered) settingsPage.prepare(settingsPage.activeGroup)
            onClicked: root.toggleSettings()
            Behavior on opacity { NumberAnimation { duration: design.fast } }
        }
    }

    Shortcut { sequence: "F11"; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: "Escape"; enabled: root.page === 0 && root.visibility === Window.FullScreen && !coverViewer.visible; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: root.pref("shortcut/settings", "Ctrl+,"); onActivated: root.toggleSettings() }
    Shortcut { sequence: root.pref("shortcut/devices", "Ctrl+Shift+D"); onActivated: root.openSettings(1, 0) }
    Shortcut { sequence: root.pref("shortcut/desktop", "Ctrl+Shift+L"); onActivated: desktop.toggleRequested() }
    Shortcut { sequence: root.pref("shortcut/floating", "Ctrl+Shift+P"); onActivated: floating.visible = !floating.visible }
    Shortcut { sequence: root.pref("shortcut/favorite", "Ctrl+Shift+F"); enabled: root.supports("favorite") && !backend.favoritePending; onActivated: backend.command("favorite", backend.favoriteKnown && backend.favorited ? 0 : 1) }
    Shortcut { sequence: "Escape"; enabled: root.page === 2 && !mainDialogs.coverDialogVisible && !mainDialogs.matchDialogVisible && !settingsPage.paletteOpen && !coverViewer.visible; onActivated: root.changePage(0) }

    Connections {
        target: backend
        ignoreUnknownSignals: true
        function onSettingsChanged() { root.settingsRevision++ }
        function onNotification(message) { mainDialogs.showFeedback(message) }
        function onUpdateAvailable(version, url) { mainDialogs.openUpdateAvailable(version) }
        function onUpdateChanged() { mainDialogs.syncUpdateBusy(backend.updateBusy) }
        function onShowWindow() { root.show(); root.raise(); root.requestActivate() }
    }
}
