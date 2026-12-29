pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Motion.js" as Motion

Item {
    id: canvas
    objectName: "nowPlayingCanvas"
    required property var controller
    property int settingsRevision: 0
    property bool light: false
    property bool motion: true
    property bool lyricsEnabled: true
    property color textColor: "#f5f5fa"
    property color secondaryColor: "#bdc5d5"
    property color accent: "#b7d9c6"
    property bool ready: false
    property bool changingLayout: false
    readonly property int storedMode: { settingsRevision; return controller.setting("home/layout", 0) }
    property int localMode: -1
    readonly property int mode: localMode >= 0 ? localMode : storedMode
    property bool pendingLocalSwitch: false
    onStoredModeChanged: if (localMode >= 0 && !persistLayout.running && storedMode !== localMode) localMode = -1
    Timer {
        id: persistLayout
        interval: canvas.duration(320, "layout") + 60
        onTriggered: {
            const m = canvas.localMode
            if (m >= 0) {
                canvas.controller.setSetting("home/layout", m)
                canvas.localMode = -1
            }
        }
    }
    Component.onDestruction: if (persistLayout.running) {
        persistLayout.stop()
        const m = localMode
        if (m >= 0) {
            controller.setSetting("home/layout", m)
            localMode = -1
        }
    }

    property real rasterScale: 1
    property Item hintSource: null
    property bool liquidHints: true
    property real artworkDeparture: 0
    property real metadataDeparture: 0
    property real lyricsDeparture: 0

    readonly property real artworkScale: { settingsRevision; return Math.max(0.55, Math.min(1.35, controller.setting("home/artworkScale", 1))) }
    readonly property bool split: mode !== 0 && width > 780 && width / Math.max(1, height) > 1.12
    readonly property string layoutKey: "home/layouts/" + mode + "/"
    readonly property var layoutConfiguration: {
        settingsRevision
        return {
            alignment: controller.setting(layoutKey + "alignment", split ? controller.setting("lyrics/alignment", "left") : "center"),
            titleX: controller.setting(layoutKey + "titleX", 0),
            titleY: controller.setting(layoutKey + "titleY", 0),
            lyricsX: controller.setting(layoutKey + "lyricsX", 0),
            lyricsY: controller.setting(layoutKey + "lyricsY", 0),
            coverX: controller.setting(layoutKey + "coverX", 0),
            coverY: controller.setting(layoutKey + "coverY", 0),
            overallScale: Math.max(0.6, Math.min(1.5, controller.setting(layoutKey + "overallScale", 1))),
            coverScale: Math.max(0.5, Math.min(1.5, controller.setting(layoutKey + "coverScale", 1))),
            titleScale: Math.max(0.6, Math.min(1.6, controller.setting(layoutKey + "titleScale", 1))),
            lyricsScale: Math.max(0.6, Math.min(1.6, controller.setting(layoutKey + "lyricsScale", 1)))
        }
    }
    readonly property real effectiveCoverScale: artworkScale * layoutConfiguration.coverScale * layoutConfiguration.overallScale
    readonly property real effectiveTitleScale: layoutConfiguration.titleScale * layoutConfiguration.overallScale
    readonly property real effectiveLyricsScale: layoutConfiguration.lyricsScale * layoutConfiguration.overallScale
    readonly property real wideStageFactor: Math.max(0, Math.min(1, (width - 1050) / 600))
    readonly property real baseArtworkShare: split && lyricsMode ? (0.46 - 0.078 * wideStageFactor) : 0.46
    readonly property real artworkShare: Math.min(0.62, baseArtworkShare + Math.max(0, effectiveCoverScale - 1) * 0.4)
    readonly property string layoutAlignment: layoutConfiguration.alignment
    readonly property real targetTextAlignment: layoutAlignment === "left" ? 1 : layoutAlignment === "right" ? -1 : 0

    property real contentReveal: 0
    property bool resettingLyrics: false
    readonly property bool loadingLyrics: !!controller.lyricsLoading && displayingLyrics
    Timer { id: loadingDelay; interval: 140; onTriggered: loadingFeedback.show = canvas.loadingLyrics }
    onTrackIdentityChanged: if (ready) {
        resettingLyrics = true
        contentReveal = 0
        cancelTransitionForResize()
        Qt.callLater(function() { resettingLyrics = false; showLoadedLyrics() })
    }
    function showLoadedLyrics() { contentReveal = controller.lyrics.length && !loadingLyrics ? 1 : 0 }
    Connections { target: canvas.controller; ignoreUnknownSignals: true; function onLyricsChanged() { canvas.showLoadedLyrics() } }
    onLoadingLyricsChanged: { if (loadingLyrics) loadingDelay.restart(); else { loadingDelay.stop(); loadingFeedback.show = false } showLoadedLyrics() }
    function duration(ms, scope) { return Motion.duration(ms, Motion.rate(controller, settingsRevision, scope)) }
    Behavior on contentReveal {
        enabled: !canvas.resettingLyrics
        NumberAnimation { duration: canvas.motion && canvas.active ? canvas.duration(240, "lyricsHighlight") : 0; easing.type: Easing.OutCubic }
    }

    readonly property bool lyricsMode: mode === 2
    readonly property bool displayingLyrics: lyricsEnabled && mode !== 1
    readonly property string trackIdentity: controller.title + "\u0000" + controller.artist + "\u0000" + controller.appName
    readonly property bool active: visible && Window.window && Window.window.visible && Window.window.visibility !== Window.Minimized

    signal connectRequested()
    signal matchRequested()
    signal seekRequested(real position)
    signal artworkMenuRequested(Item item, real x, real y)

    readonly property Item artworkItem: artwork
    property bool artworkHidden: false
    readonly property real lyricFocus: 1 - homeLyrics.expansion
    property real transitionProgress: 1
    property real textAlignment: split ? 1 : 0
    property real restingAlignment: 0
    property var fromGeometry: ({})
    property var toGeometry: ({})
    property int transitionGeneration: 0

    function rectOf(item) { return Qt.rect(item.x, item.y, item.width, item.height) }
    function mix(a, b) { return a + (b - a) * transitionProgress }
    function coverTravel(p, outward) { return outward ? 1 - Math.pow(1 - p, 6) : Math.pow(p, 6) }
    function coverExtent(p, shrinking) { return shrinking ? 1 - Math.pow(1 - p, 3) : p * p }
    function metadataVertical(p, outward) { return outward ? Math.pow(p, 3) : 1 - Math.pow(1 - p, 3) }
    function targetLyricScale() {
        const baseScale = lyricsMode ? (split ? 1 : 0.9) : 0.85
        return baseScale * effectiveLyricsScale
    }

    function geometry(name, target) {
        if (!changingLayout) return target
        const a = fromGeometry[name], b = toGeometry[name] || a
        if (name === "cover" && Math.abs(b.x - a.x) > 1) {
            // Clear the text's path before enlarging the artwork; reverse the
            // trajectory when returning. Both axes still share one clock.
            const p = transitionProgress, outward = b.x < a.x
            const travel = coverTravel(p, outward)
            const extent = coverExtent(p, b.width < a.width)
            return Qt.rect(
                a.x + (b.x - a.x) * travel,
                a.y + (b.y - a.y) * (outward ? p * p * p : p),
                a.width + (b.width - a.width) * extent,
                a.height + (b.height - a.height) * extent
            )
        }
        let vertical = transitionProgress
        if (name === "metadata" && Math.abs(toGeometry.cover.x - fromGeometry.cover.x) > 1)
            vertical = metadataVertical(transitionProgress, toGeometry.cover.x < fromGeometry.cover.x)
        let y = a.y + (b.y - a.y) * vertical
        if (name === "metadata") {
            const cover = geometry("cover", coverTarget)
            const titleX = fromGeometry.titleX + (toGeometry.titleX - fromGeometry.titleX) * horizontalProgress()
            const clearance = Math.max(0, Math.min(1, (titleX - cover.x - cover.width) / 32))
            const released = clearance * clearance * (3 - 2 * clearance)
            y += (Math.max(y, cover.y + cover.height + 14) - y) * (1 - released)
        }
        return Qt.rect(mix(a.x, b.x), y, mix(a.width, b.width), mix(a.height, b.height))
    }

    function alignedRect(rect, dx, dy, content, lyric) {
        const anchor = (1 - targetTextAlignment) / 2
        const trim = content ? Math.min(Math.abs(dx) * 2, Math.max(0, rect.width - 80)) : 0
        const vertical = lyric ? Math.min(Math.abs(dy) * 2, Math.max(0, rect.height - 60)) : 0
        const w = rect.width - trim, h = rect.height - vertical
        const focus = lyricsMode ? controller.setting("lyrics/focus", 0.45) : 0.5
        return Qt.rect(
            Math.max(0, Math.min(Math.max(0, width - w), rect.x + dx + trim * anchor)),
            Math.max(0, Math.min(Math.max(0, height - h), rect.y + dy + vertical * focus)),
            w, h
        )
    }

    function freezeGeometry() {
        const primaryScreenX = homeLyrics.x + lyricsView.x + lyricsView.primaryRect.x * lyricsView.scale
        const primaryScreenY = homeLyrics.y + lyricsView.y + (lyricsView.primaryRect.y + lyricsView.primaryRect.height / 2) * lyricsView.scale
        const current = {
            cover: rectOf(artwork),
            metadata: rectOf(metadata),
            lyrics: homeLyrics.opacity > 0.001
                  ? rectOf(homeLyrics)
                  : Qt.rect(metadata.x, Math.max(metadata.y + metadata.height + 16, artwork.y + artwork.height + 14), metadata.width, 76),
            expansion: homeLyrics.expansion,
            lyricScale: lyricsView.scale,
            primaryScreenX: primaryScreenX,
            primaryScreenY: primaryScreenY,
            primaryScrolling: lyricsView.primaryScrolling,
            viewHeight: Math.max(280, homeLyrics.height),
            alignment: textAlignment,
            lyricAlignment: homeLyrics.currentAlignment,
            titleX: metadata.x + titleLabel.x,
            titleHeight: titleLabel.height,
            titleScale: metadata.currentTitleScale,
            artistX: metadata.x + artistLabel.x,
            sourceX: metadata.x + sourceLabel.x,
            lyricOpacity: homeLyrics.opacity
        }
        layoutMotion.stop()
        fromGeometry = current
        toGeometry = current
        transitionProgress = 0
        changingLayout = true
    }

    function startPolishedTransition(generation) {
        if (generation !== canvas.transitionGeneration) return
        slots.ensurePolished()
        const targetExpansion = lyricsMode ? 1 : 0
        const targetLyricRect = displayingLyrics ? lyricTarget : fromGeometry.lyrics
        const targetPrimaryScreenY = lyricsMode
            ? targetLyricRect.y + (lyricsView.primaryRect.y + lyricsView.primaryRect.height / 2) * targetLyricScale()
            : targetLyricRect.y + targetLyricRect.height / 2
        toGeometry = {
            cover: coverTarget,
            metadata: metadataTarget,
            lyrics: targetLyricRect,
            expansion: targetExpansion,
            lyricScale: displayingLyrics ? targetLyricScale() : fromGeometry.lyricScale,
            primaryScreenY: displayingLyrics ? targetPrimaryScreenY : fromGeometry.primaryScreenY,
            viewHeight: Math.max(280, targetLyricRect.height),
            alignment: targetTextAlignment,
            lyricAlignment: displayingLyrics ? targetTextAlignment : fromGeometry.lyricAlignment,
            titleX: textTargetX(titleLabel),
            titleHeight: titleMeasure.implicitHeight,
            titleScale: effectiveTitleScale,
            artistX: textTargetX(artistLabel),
            sourceX: textTargetX(sourceLabel),
            lyricOpacity: displayingLyrics && controller.lyrics.length ? 1 : 0
        }
        if (motion) layoutMotion.start()
        else { restingAlignment = targetTextAlignment; transitionProgress = 1; changingLayout = false }
    }

    function scheduleTransition(immediate) {
        const generation = ++transitionGeneration
        if (immediate) { startPolishedTransition(generation); return }
        Qt.callLater(function() { startPolishedTransition(generation) })
    }

    function textTargetX(label) {
        return metadataTarget.x + (metadataTarget.width - Math.min(label.implicitWidth, metadataTarget.width)) * ((1 - targetTextAlignment) / 2)
    }
    function horizontalProgress() {
        const p = transitionProgress
        return Math.abs(toGeometry.cover.x - fromGeometry.cover.x) > 1
             ? coverTravel(p, toGeometry.cover.x < fromGeometry.cover.x)
             : p
    }
    function textX(label, key) {
        if (!changingLayout) return (metadata.width - label.width) * (1 - textAlignment) / 2
        const p = horizontalProgress()
        return fromGeometry[key] + (toGeometry[key] - fromGeometry[key]) * p - metadata.x
    }

    function beginNextLayout() {
        freezeGeometry()
        pendingLocalSwitch = true
        localMode = (mode + 1) % 3
        persistLayout.restart()
        pendingLocalSwitch = false
        if (ready) {
            if (!active) cancelTransitionForResize()
            else scheduleTransition(true)
        }
    }
    function nextLayout() { beginNextLayout() }

    onModeChanged: if (ready && !pendingLocalSwitch) {
        if (!active) cancelTransitionForResize()
        else { if (!changingLayout) freezeGeometry(); scheduleTransition(false) }
    }
    onArtworkScaleChanged: cancelTransitionForResize()
    onWidthChanged: cancelTransitionForResize()
    onHeightChanged: cancelTransitionForResize()
    onActiveChanged: if (!active) cancelTransitionForResize()
    readonly property string layoutSignature: JSON.stringify(layoutConfiguration)
    onLayoutSignatureChanged: if (ready && !pendingLocalSwitch) {
        if (!active) cancelTransitionForResize()
        else { freezeGeometry(); scheduleTransition(false) }
    }
    function cancelTransitionForResize() {
        if (!ready) return
        restingAlignment = targetTextAlignment
        ++transitionGeneration
        layoutMotion.stop()
        transitionProgress = 1
        changingLayout = false
        Qt.callLater(polishLayout)
    }
    function polishLayout() { slots.ensurePolished() }
    Component.onCompleted: { restingAlignment = targetTextAlignment; ready = true; showLoadedLyrics() }

    NumberAnimation {
        id: layoutMotion
        target: canvas
        property: "transitionProgress"
        from: 0; to: 1
        duration: canvas.duration(320, "layout")
        easing.type: Easing.InOutCubic
        onFinished: {
            canvas.restingAlignment = canvas.toGeometry.alignment
            canvas.changingLayout = false
        }
    }
    Binding {
        target: canvas
        property: "textAlignment"
        value: canvas.changingLayout ? canvas.mix(canvas.fromGeometry.alignment, canvas.toGeometry.alignment) : canvas.restingAlignment
    }

    TypographyTokens { id: typography }
    DesignTokens { id: tokens; light: canvas.light; motion: canvas.motion; accent: canvas.accent }

    GridLayout {
        id: slots
        anchors.fill: parent
        anchors.topMargin: canvas.split && canvas.lyricsMode ? Math.min(40, canvas.height * 0.07) : 0
        anchors.bottomMargin: anchors.topMargin
        columns: canvas.split ? 2 : 1
        rowSpacing: canvas.split ? 24 : 14
        columnSpacing: Math.max(32, Math.min(canvas.lyricsMode ? 64 : 72, canvas.width * (canvas.lyricsMode ? 0.055 : 0.065)))

        Item {
            id: coverSlot
            Layout.row: 0; Layout.column: 0; Layout.rowSpan: canvas.split ? 2 : 1
            Layout.fillWidth: true; Layout.fillHeight: canvas.split || !canvas.lyricsMode
            Layout.preferredWidth: canvas.split ? (slots.width - slots.columnSpacing) * canvas.artworkShare : slots.width
            Layout.preferredHeight: canvas.split ? slots.height
                : canvas.lyricsMode ? Math.min(180, slots.height * 0.32) * Math.max(1, canvas.effectiveCoverScale)
                : Math.max(110, slots.height - metadata.implicitHeight - (canvas.displayingLyrics ? Math.round(74 * canvas.effectiveLyricsScale) : 0) - 20)
            Layout.minimumHeight: 90
        }
        Item {
            id: metadataSlot
            Layout.topMargin: canvas.split && canvas.lyricsMode ? 28 : 0
            Layout.row: canvas.split ? 0 : 1; Layout.column: canvas.split ? 1 : 0
            Layout.fillWidth: true; Layout.fillHeight: canvas.split && !canvas.lyricsMode
            Layout.preferredWidth: canvas.split ? (slots.width - slots.columnSpacing) * (1 - canvas.artworkShare) : slots.width
            Layout.preferredHeight: metadata.implicitHeight
            Layout.minimumHeight: metadata.implicitHeight
        }
        Item {
            id: lyricSlot
            Layout.row: canvas.split ? 1 : 2; Layout.column: canvas.split ? 1 : 0
            Layout.fillWidth: true; Layout.fillHeight: canvas.lyricsMode
            Layout.preferredHeight: canvas.displayingLyrics ? (canvas.lyricsMode ? Math.max(100, slots.height * 0.42) : Math.round(76 * canvas.effectiveLyricsScale)) : 0
            Layout.minimumHeight: canvas.displayingLyrics ? Math.min(70, slots.height * 0.18) : 0
            visible: canvas.displayingLyrics
        }
    }

    readonly property rect rawCoverTarget: Qt.rect(coverSlot.x + (coverSlot.width - artworkExtent) / 2, coverSlot.y + (coverSlot.height - artworkExtent) / 2, artworkExtent, artworkExtent)
    readonly property rect rawMetadataTarget: Qt.rect(metadataSlot.x, split && !lyricsMode ? coverSlot.y + (coverSlot.height - metadata.implicitHeight) / 2 : metadataSlot.y, metadataSlot.width, metadata.implicitHeight)
    readonly property rect rawLyricTarget: Qt.rect(lyricSlot.x, lyricSlot.y, lyricSlot.width, Math.max(1, lyricSlot.height))
    readonly property rect coverTarget: alignedRect(rawCoverTarget, layoutConfiguration.coverX, layoutConfiguration.coverY)
    readonly property rect metadataTarget: alignedRect(rawMetadataTarget, layoutConfiguration.titleX, layoutConfiguration.titleY, true, false)
    readonly property rect lyricTarget: alignedRect(rawLyricTarget, layoutConfiguration.lyricsX, layoutConfiguration.lyricsY, true, true)
    readonly property rect coverGeometry: geometry("cover", coverTarget)
    readonly property rect metadataGeometry: geometry("metadata", metadataTarget)
    readonly property rect lyricGeometry: geometry("lyrics", lyricTarget)
    readonly property real artworkLimit: Math.min(coverSlot.width, coverSlot.height)
    readonly property real nominalArtworkExtent: Math.min(
        split ? (slots.width - slots.columnSpacing) * baseArtworkShare : coverSlot.width,
        split ? coverSlot.height * 0.94 : lyricsMode ? Math.min(180, slots.height * 0.32) : artworkLimit * 0.9,
        mode === 1 ? 620 : split ? Math.min(540, Math.max(440, slots.height * 0.56)) : 460
    )
    readonly property real artworkExtent: Math.max(1, Math.min(artworkLimit, nominalArtworkExtent * effectiveCoverScale))

    CoverArtwork {
        id: artwork; objectName: "heroArtwork"
        opacity: canvas.artworkHidden ? 0 : 1
        hintSource: canvas.hintSource; light: canvas.light; liquidHints: canvas.liquidHints
        transform: Translate { y: canvas.artworkDeparture }
        width: canvas.coverGeometry.width; height: canvas.coverGeometry.height
        x: canvas.coverGeometry.x; y: canvas.coverGeometry.y
        source: canvas.controller.artwork
        motion: canvas.motion && canvas.active
        transitionDuration: canvas.duration(240, "artwork")
        rasterScale: canvas.rasterScale
        cornerRadius: { canvas.settingsRevision; return canvas.controller.setting("home/artworkRadius", 0) }
        hoverTiltEnabled: { canvas.settingsRevision; return canvas.controller.setting("home/coverHoverTilt", true) === true }
        hoverTiltStrength: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverHoverTiltStrength", 1.0)) }
        baseTiltAngle: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverTiltBaseAngle", 0)) }
        baseTiltDirection: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverTiltDirection", 0)) }
        materialEnabled: { canvas.settingsRevision; return canvas.controller.setting("home/coverMaterialEnabled", true) === true }
        sheenIntensity: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverSheenIntensity", 0.36)) }
        sheenRoughness: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverSheenRoughness", 0.58)) }
        lightAngle: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverLightAngle", 315)) }
        lightElevation: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverLightElevation", 48)) }
        shadowIntensity: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverShadowIntensity", 0.34)) }
        shadowBlur: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverShadowBlur", 32)) }
        shadowOffsetY: { canvas.settingsRevision; return Number(canvas.controller.setting("home/coverShadowOffsetY", 12)) }
        ambientColor: canvas.controller.ambientPrimary || canvas.accent
        onActivated: canvas.nextLayout()
        onContextRequested: function(x, y) { canvas.artworkMenuRequested(artwork, x, y) }
        actionText: qsTr("Switch layout")
    }

    Item {
        id: metadata; objectName: "trackMetadata"
        readonly property real currentTitleScale: canvas.changingLayout
            ? canvas.mix(canvas.fromGeometry.titleScale || canvas.effectiveTitleScale, canvas.toGeometry.titleScale || canvas.effectiveTitleScale)
            : canvas.effectiveTitleScale
        readonly property real visualScale: currentTitleScale / Math.max(0.1, canvas.effectiveTitleScale)
        transform: Translate { y: canvas.metadataDeparture }
        x: canvas.metadataGeometry.x; y: canvas.metadataGeometry.y
        width: canvas.metadataGeometry.width; height: canvas.metadataGeometry.height
        implicitHeight: titleMeasure.implicitHeight + (artistLabel.visible ? artistLabel.implicitHeight + 7 : 0) + (sourceLabel.visible ? sourceLabel.implicitHeight + 7 : 0) + (connectButton.visible ? 43 : 0)

        Text {
            id: titleMeasure; visible: false
            width: Math.max(80, metadataSlot.width - 2 * Math.abs(canvas.layoutConfiguration.titleX))
            text: titleLabel.displayTitle; textFormat: Text.PlainText
            font: titleLabel.font; wrapMode: Text.Wrap; maximumLineCount: 2
        }
        Label {
            id: titleLabel; objectName: "trackTitle"
            width: Math.min(implicitWidth, metadata.width)
            x: canvas.textX(titleLabel, "titleX")
            scale: metadata.visualScale
            transformOrigin: Item.TopLeft
            readonly property string rawTitle: canvas.controller.title || qsTr("No media")
            readonly property string baseTitle: { const title = rawTitle; return typeof canvas.controller.titleForSearch === "function" ? canvas.controller.titleForSearch() || title : title }
            readonly property string suffix: rawTitle.trim().slice(baseTitle.length)
            readonly property bool hideSuffix: { canvas.settingsRevision; return canvas.controller.setting("home/hideTitleSuffix", false) }
            readonly property string displayTitle: hideSuffix ? baseTitle : rawTitle
            function escapeTitle(value) { return value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
            text: hideSuffix || !suffix ? escapeTitle(displayTitle) : escapeTitle(baseTitle) + '<font color="' + canvas.secondaryColor + '">' + escapeTitle(suffix) + '</font>'
            textFormat: Text.StyledText; Accessible.name: displayTitle
            height: titleMeasure.implicitHeight
            color: canvas.textColor
            font.family: typography.resolvedFamily(displayTitle, tokens.displayFamily)
            font.weight: 500
            font.pixelSize: Math.max(16, Math.round(Math.max(26, Math.min(32, canvas.width * 0.04)) * canvas.effectiveTitleScale))
            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            horizontalAlignment: Text.AlignLeft
        }
        Label {
            id: artistLabel
            width: Math.min(implicitWidth, metadata.width)
            x: canvas.textX(artistLabel, "artistX")
            y: titleLabel.height * metadata.visualScale + 7 * metadata.visualScale
            scale: metadata.visualScale
            transformOrigin: Item.TopLeft
            visible: text.length > 0
            text: canvas.controller.artist; textFormat: Text.PlainText
            color: canvas.secondaryColor
            font.family: tokens.family
            font.pixelSize: Math.max(11, Math.round(16 * canvas.effectiveTitleScale))
            font.weight: 400
            elide: Text.ElideRight; horizontalAlignment: Text.AlignLeft
        }
        Label {
            id: sourceLabel
            width: Math.min(implicitWidth, metadata.width)
            x: canvas.textX(sourceLabel, "sourceX")
            y: (artistLabel.visible ? artistLabel.y + artistLabel.height * metadata.visualScale : titleLabel.height * metadata.visualScale) + 7 * metadata.visualScale
            scale: metadata.visualScale
            transformOrigin: Item.TopLeft
            visible: text.length > 0
            text: canvas.controller.appName; textFormat: Text.PlainText
            color: canvas.secondaryColor; opacity: 0.74
            font.family: tokens.family
            font.pixelSize: Math.max(10, Math.round(12 * canvas.effectiveTitleScale))
            elide: Text.ElideRight; horizontalAlignment: Text.AlignLeft
        }
        Button {
            id: connectButton
            visible: !canvas.controller.online && !canvas.controller.title
            x: (metadata.width - width) * (1 - canvas.textAlignment) / 2
            y: (sourceLabel.visible ? sourceLabel.y + sourceLabel.height : artistLabel.visible ? artistLabel.y + artistLabel.height : titleLabel.height) + 7
            text: qsTr("Connect device"); Accessible.name: text
            implicitHeight: 36; leftPadding: 16; rightPadding: 16
            background: Rectangle { radius: 18; color: canvas.accent; opacity: parent.down ? 0.75 : parent.hovered ? 0.9 : 1; border.width: parent.visualFocus ? 2 : 0; border.color: canvas.textColor }
            contentItem: Label { text: parent.text; color: tokens.accentText; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.family: tokens.family; font.weight: 500 }
            onClicked: canvas.connectRequested()
        }
    }

    Item {
        id: homeLyrics; objectName: "homeLyrics"
        transform: Translate { y: canvas.lyricsDeparture }

        readonly property bool fadingOut: canvas.changingLayout && !canvas.displayingLyrics && canvas.fromGeometry.lyricOpacity > 0.001
        readonly property bool returning: canvas.changingLayout && !fadingOut && canvas.fromGeometry.expansion > canvas.toGeometry.expansion + 0.01
        readonly property real travel: canvas.changingLayout ? canvas.transitionProgress : 0
        readonly property real verticalProgress: returning && Math.abs(canvas.toGeometry.cover.x - canvas.fromGeometry.cover.x) > 1
            ? canvas.metadataVertical(travel, false)
            : travel
        readonly property real horizProgress: returning ? canvas.horizontalProgress() : travel

        // L-shape horizontal box when returning (2 -> 0): drop vertically first, then glide left.
        x: returning
            ? canvas.fromGeometry.lyrics.x + (canvas.toGeometry.lyrics.x - canvas.fromGeometry.lyrics.x) * horizProgress
            : canvas.lyricGeometry.x
        y: canvas.lyricGeometry.y
        width: returning
            ? canvas.fromGeometry.lyrics.width + (canvas.toGeometry.lyrics.width - canvas.fromGeometry.lyrics.width) * horizProgress
            : canvas.lyricGeometry.width
        height: canvas.lyricGeometry.height

        readonly property real expansion: canvas.changingLayout
            ? (canvas.fromGeometry.lyricOpacity <= 0.001 ? canvas.toGeometry.expansion
               : fadingOut ? canvas.fromGeometry.expansion
               : canvas.mix(canvas.fromGeometry.expansion, canvas.toGeometry.expansion))
            : (canvas.lyricsMode ? 1 : 0)

        readonly property real currentAlignment: canvas.changingLayout
            ? (fadingOut ? canvas.fromGeometry.lyricAlignment
               : canvas.fromGeometry.lyricAlignment + (canvas.toGeometry.lyricAlignment - canvas.fromGeometry.lyricAlignment) * horizProgress)
            : canvas.restingAlignment

        readonly property real currentScale: canvas.changingLayout
            ? (canvas.fromGeometry.lyricOpacity <= 0.001 ? canvas.toGeometry.lyricScale
               : canvas.fromGeometry.lyricScale + (canvas.toGeometry.lyricScale - canvas.fromGeometry.lyricScale) * travel)
            : canvas.targetLyricScale()

        opacity: canvas.changingLayout
            ? canvas.fromGeometry.lyricOpacity + (canvas.toGeometry.lyricOpacity - canvas.fromGeometry.lyricOpacity) * (canvas.toGeometry.lyricOpacity > canvas.fromGeometry.lyricOpacity ? canvas.transitionProgress * canvas.transitionProgress : canvas.transitionProgress)
            : (canvas.displayingLyrics && canvas.controller.lyrics.length ? 1 : 0)
        visible: opacity > 0.001

        // Single LyricView masked by lyricfocus.frag (originalFocus = 1 - expansion).
        // Rapid layout switches can never expose duplicate or crossfading lyric elements.
        LyricView {
            id: lyricsView; objectName: "homeLyricView"
            readonly property real baseScale: Math.max(0.25, homeLyrics.currentScale)
            readonly property bool returningScroll: homeLyrics.returning && (canvas.fromGeometry.primaryScrolling === true || primaryScrolling)
            width: homeLyrics.returning && !returningScroll
                ? Math.max(canvas.fromGeometry.lyrics.width, canvas.toGeometry.lyrics.width) / baseScale
                : homeLyrics.width / baseScale
            height: homeLyrics.returning
                ? canvas.fromGeometry.viewHeight / Math.max(0.25, canvas.fromGeometry.lyricScale)
                : Math.max(280, homeLyrics.height) / baseScale
            readonly property real toAlignPos: (1 - (canvas.toGeometry.lyricAlignment || 0)) / 2
            readonly property real toPrimaryScreenX: canvas.changingLayout
                ? canvas.toGeometry.lyrics.x
                  + (canvas.toGeometry.lyrics.width - primaryRect.width * canvas.toGeometry.lyricScale) * toAlignPos
                  + inkPadding * activeScale * canvas.toGeometry.lyricScale * (2 * toAlignPos - 1)
                : 0
            readonly property real returningScreenX: canvas.changingLayout
                ? canvas.fromGeometry.primaryScreenX + (toPrimaryScreenX - canvas.fromGeometry.primaryScreenX) * homeLyrics.horizProgress
                : 0
            x: homeLyrics.returning && !returningScroll
                ? returningScreenX - homeLyrics.x - primaryRect.x * scale
                : 0
            readonly property real primaryCenterInView: (primaryRect.y + primaryRect.height / 2) * scale
            readonly property real singleLineY: homeLyrics.height / 2 - primaryCenterInView
            readonly property real returningScreenY: canvas.changingLayout
                ? canvas.fromGeometry.primaryScreenY + (canvas.toGeometry.primaryScreenY - canvas.fromGeometry.primaryScreenY) * homeLyrics.verticalProgress
                : 0
            y: homeLyrics.returning
                ? returningScreenY - homeLyrics.y - primaryCenterInView
                : singleLineY * (1 - homeLyrics.expansion)

            controller: canvas.controller
            settingsRevision: canvas.settingsRevision
            settingsPrefix: "lyrics"
            flushAlignment: true
            alignmentAnimation: false
            alignmentPosition: homeLyrics.returning && !returningScroll
                ? (1 - canvas.fromGeometry.lyricAlignment) / 2
                : (1 - homeLyrics.currentAlignment) / 2
            compact: false
            singleLine: !canvas.lyricsMode && !canvas.changingLayout
            originalFocus: homeLyrics.returning ? Motion.outCubic(1 - homeLyrics.expansion) : (1 - homeLyrics.expansion)
            rasterScale: canvas.rasterScale * baseScale
            light: canvas.light
            opacity: canvas.contentReveal
            transformOrigin: Item.TopLeft
            scale: baseScale
            configuration: ({
                alignment: canvas.layoutAlignment,
                fontSize: canvas.controller.setting("lyrics/fontSize", 28)
            })
            textColor: canvas.textColor
            inactiveColor: canvas.secondaryColor
            motion: canvas.motion && !canvas.changingLayout
            onSeekRequested: function(position) { canvas.seekRequested(position) }
        }
    }

    Item {
        id: loadingFeedback; objectName: "lyricLoadingFeedback"
        property bool show: false
        x: canvas.lyricTarget.x; y: canvas.lyricTarget.y; width: canvas.lyricTarget.width; height: Math.min(80, canvas.lyricTarget.height)
        opacity: show ? 1 : 0; visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: canvas.motion && canvas.active ? canvas.duration(180, "lyricsHighlight") : 0 } }
        BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; running: loadingFeedback.visible && canvas.active; Accessible.name: qsTr("Matching lyrics…") }
    }

    RowLayout {
        x: lyricSlot.x; y: lyricSlot.y; width: lyricSlot.width; height: 42
        visible: canvas.displayingLyrics && !canvas.controller.lyrics.length && !canvas.loadingLyrics && canvas.controller.title.length > 0
        Label { Layout.fillWidth: true; text: canvas.controller.lyricsLoading ? qsTr("Matching lyrics…") : qsTr("No lyrics"); color: canvas.secondaryColor; horizontalAlignment: Text.AlignLeft }
        Button { text: qsTr("Match lyrics"); flat: true; enabled: !canvas.controller.lyricsLoading; onClicked: canvas.matchRequested() }
    }
}
