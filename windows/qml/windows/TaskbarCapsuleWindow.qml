pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import DroidMediaLink 1.0 as NativeFrame
import "../components"
import "../components/Icons.js" as Icons

Window {
    id: capsuleWindow
    objectName: "taskbarCapsule"

    required property var controller
    property int settingsRevision: 0
    property string iconFontFamily: ""
    property bool motion: true
    property color accent: "#7ca58d"
    property bool previewHover: false

    signal openMainRequested()
    signal settingsRequested()

    TypographyTokens { id: capsuleType }

    readonly property int capsuleWidth: Math.max(180, Math.min(480, Math.round(Number(pref("taskbarCapsule/maxWidth", 230)))))
    readonly property int capsuleHeight: Math.max(32, Math.min(56, Math.round(Number(pref("taskbarCapsule/height", 40)))))
    readonly property int coverSize: Math.max(22, Math.min(36, capsuleHeight - 12))
    readonly property int coverMargin: Math.round((capsuleHeight - coverSize) * 0.5)
    readonly property bool enabledSetting: pref("taskbarCapsule/enabled", false) === true
    readonly property string anchorSetting: String(pref("taskbarCapsule/anchor", "left"))
    readonly property int offsetXSetting: Number(pref("taskbarCapsule/offsetX", 0))
    readonly property int offsetYSetting: Number(pref("taskbarCapsule/offsetY", 0))
    readonly property bool lockedSetting: pref("taskbarCapsule/locked", true) === true
    readonly property bool lyricModeEnabled: pref("taskbarCapsule/lyricMode", false) === true
    readonly property string lyricSubMode: String(pref("taskbarCapsule/lyricSubMode", "translation"))
    readonly property string lyricLongLine: String(pref("taskbarCapsule/longLine", "scroll"))
    readonly property bool hideOnFullscreenSetting: pref("taskbarCapsule/hideOnFullscreen", true) === true
    readonly property bool fpsLimitEnabledSetting: pref("taskbarCapsule/fpsLimitEnabled", true) === true
    readonly property int fpsLimitSetting: Math.max(15, Math.min(120, Math.round(Number(pref("taskbarCapsule/fpsLimit", 60)))))
    readonly property int fpsFrameInterval: Math.max(8, Math.round(1000 / fpsLimitSetting))
    readonly property bool performanceModeSetting: pref("taskbarCapsule/performanceMode", false) === true
    readonly property bool scrollWordTiming: pref("lyrics/scrollWordTiming", false) === true
    readonly property bool effectiveMotion: motion && !performanceModeSetting
    readonly property bool lightTaskbar: capsuleController.systemUsesLightTheme
    readonly property bool shouldShow: enabledSetting && !capsuleController.shouldAutoHide
    readonly property color primaryTextColor: lightTaskbar ? "#1A1A1A" : "#FFFFFF"
    readonly property bool controlsHovered: favBtn.hovered || prevBtn.hovered || playBtn.hovered || nextBtn.hovered
    readonly property bool hoveredState: previewHover || capsuleHover.hovered || controlsHovered || capsuleController.dragging || contextMenuWindow.visible
    readonly property bool isFavorited: controller && controller.favoriteKnown && controller.favorited

    // Lyric data resolution for Lyric Mode
    readonly property var lyricRows: controller ? controller.lyrics : []
    readonly property int currentLyricIndex: controller ? controller.currentLine : -1
    readonly property bool hasLyrics: lyricRows && lyricRows.length > 0
    readonly property var activeLyricRow: (hasLyrics && currentLyricIndex >= 0 && currentLyricIndex < lyricRows.length) ? lyricRows[currentLyricIndex] : null
    readonly property var nextLyricRow: (hasLyrics && currentLyricIndex >= 0 && currentLyricIndex + 1 < lyricRows.length) ? lyricRows[currentLyricIndex + 1] : null
    readonly property string songTitleText: (controller && controller.title) ? controller.title : qsTranslate("Main", "No media")
    readonly property string songArtistText: (controller && controller.artist) ? controller.artist : ""
    readonly property string currentLyricText: activeLyricRow ? String(activeLyricRow.text || "").trim() : ""
    readonly property string currentLyricTranslation: activeLyricRow ? String(activeLyricRow.translation || "").trim() : ""
    readonly property string nextLyricText: nextLyricRow ? String(nextLyricRow.text || "").trim() : ""

    readonly property bool lyricActive: lyricModeEnabled && hasLyrics && currentLyricText.length > 0
    readonly property string lyricLine1: {
        if (!lyricActive) return songTitleText
        if (lyricSubMode === "single") return songTitleText
        return currentLyricText
    }
    readonly property string lyricLine2: {
        if (!lyricActive) return songArtistText
        if (lyricSubMode === "single") return currentLyricText
        if (lyricSubMode === "translation" && currentLyricTranslation.length > 0) return currentLyricTranslation
        return nextLyricText
    }

    property real hoverProgress: hoveredState ? 1 : 0
    property real revealOpacity: 0

    Behavior on hoverProgress {
        enabled: capsuleWindow.effectiveMotion
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    Behavior on revealOpacity {
        enabled: capsuleWindow.effectiveMotion
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    function pref(key, fallback) {
        var rev = settingsRevision
        return controller ? controller.setting(key, fallback) : fallback
    }

    function supports(cmd) {
        return controller && controller.online && controller.commands.indexOf(cmd) >= 0
    }

    function resolvedFont(sample) {
        return capsuleType.resolvedFamily(sample || "", "Segoe UI Variable Text")
    }

    // Identical timeline-synchronized S-curve & word-timing Bezier solver as LyricView.qml
    function scrollControls(row) {
        const words = row && row.words ? row.words : []
        if (words.length < 2) return Qt.point(1/3, 2/3)
        const start = words[0].time, end = words[words.length - 1].end
        let total = 0
        for (let i = 0; i < words.length; i++) total += Array.from(words[i].text || "").length
        if (!(end > start) || !total) return Qt.point(1/3, 2/3)
        let aa = 0.08, ab = 0, bb = 0.08, ay = 0.08/3, by = 0.08*2/3, advance = 0
        for (let i = 0; i < words.length; i++) {
            const word = words[i], len = Array.from(word.text || "").length
            if (!len) continue
            const dist = (advance + len * 0.5) / total
            advance += len
            let lo = 0, hi = 1
            for (let n = 0; n < 16; n++) { const u = (lo + hi) / 2; if (u*u*(3 - 2*u) < dist) lo = u; else hi = u }
            const u = (lo + hi) / 2, a = 3*(1 - u)*(1 - u)*u, b = 3*(1 - u)*u*u
            const t = Math.max(0, Math.min(1, ((word.time + word.end) / 2 - start) / (end - start))) - u*u*u
            aa += a*a; ab += a*b; bb += b*b; ay += a*t; by += b*t
        }
        const det = aa*bb - ab*ab
        if (det <= 0) return Qt.point(1/3, 2/3)
        let x1 = Math.max(0.08, Math.min(0.8, (ay*bb - by*ab) / det))
        let x2 = Math.max(0.2, Math.min(0.92, (by*aa - ay*ab) / det))
        if (x1 > x2) { const mid = (x1 + x2) / 2; x1 = mid; x2 = mid }
        return Qt.point(x1, x2)
    }

    function scrollCurve(fraction, controls) {
        if (fraction <= 0) return 0
        if (fraction >= 1) return 1
        if (Math.abs(controls.x - 1/3) < 0.000001 && Math.abs(controls.y - 2/3) < 0.000001)
            return fraction * fraction * (3 - 2 * fraction)
        let lo = 0, hi = 1
        for (let i = 0; i < 22; i++) {
            const u = (lo + hi) / 2
            const x = 3*(1 - u)*(1 - u)*u*controls.x + 3*(1 - u)*u*u*controls.y + u*u*u
            if (x < fraction) lo = u; else hi = u
        }
        const u = (lo + hi) / 2
        return u * u * (3 - 2 * u)
    }

    function syncLyricClock() {
        if (controller && typeof controller.setLyricsVisible === "function")
            controller.setLyricsVisible("taskbarCapsule", visible && lyricModeEnabled)
    }

    function resetPosition() {
        if (!controller) return
        controller.setSetting("taskbarCapsule/anchor", "left")
        controller.setSetting("taskbarCapsule/offsetX", 0)
        controller.setSetting("taskbarCapsule/offsetY", 0)
        capsuleController.reposition()
    }

    function syncVisibility() {
        if (shouldShow) {
            hideAfterFade.stop()
            capsuleController.showNoActivate()
            revealOpacity = 1
        } else {
            revealOpacity = 0
            contextMenuWindow.hide()
            if (!effectiveMotion) {
                hideAfterFade.stop()
                capsuleWindow.hide()
            } else if (capsuleWindow.visible) {
                hideAfterFade.restart()
            }
        }
        syncLyricClock()
    }

    width: capsuleWidth
    height: capsuleHeight
    minimumWidth: capsuleWidth
    maximumWidth: capsuleWidth
    minimumHeight: capsuleHeight
    maximumHeight: capsuleHeight
    visible: false
    color: "transparent"
    title: qsTranslate("Main", "Taskbar capsule")
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.NoDropShadowWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    transientParent: null

    Component.onCompleted: Qt.callLater(syncVisibility)
    Component.onDestruction: if (controller && typeof controller.setLyricsVisible === "function") controller.setLyricsVisible("taskbarCapsule", false)
    onShouldShowChanged: syncVisibility()
    onVisibleChanged: syncLyricClock()
    onLyricModeEnabledChanged: syncLyricClock()
    onCapsuleWidthChanged: if (visible) Qt.callLater(capsuleController.reposition)
    onCapsuleHeightChanged: if (visible) Qt.callLater(capsuleController.reposition)
    onClosing: function(event) {
        event.accepted = false
        if (controller) controller.setSetting("taskbarCapsule/enabled", false)
    }

    Timer {
        id: hideAfterFade
        interval: 190
        onTriggered: if (!capsuleWindow.shouldShow) capsuleWindow.hide()
    }

    NativeFrame.TaskbarCapsuleController {
        id: capsuleController
        window: capsuleWindow
        active: capsuleWindow.enabledSetting
        anchor: capsuleWindow.anchorSetting
        offsetX: capsuleWindow.offsetXSetting
        offsetY: capsuleWindow.offsetYSetting
        hideOnFullscreen: capsuleWindow.hideOnFullscreenSetting
        onDragFinished: function(newOffsetX, newOffsetY) {
            if (!capsuleWindow.controller) return
            capsuleWindow.controller.setSetting("taskbarCapsule/offsetX", newOffsetX)
            capsuleWindow.controller.setSetting("taskbarCapsule/offsetY", newOffsetY)
        }
    }

    // Single lyric line using the same timeline-synchronized S-curve as LyricView.qml.
    // Zero GPU frames when text fits; FPS-capped smooth scroll or timeline-synced char stepping when overflowing.
    component LyricTextLine: Item {
        id: lLine
        property string text: ""
        property var rowData: null
        property int basePixelSize: 12
        property int fontWeight: Font.DemiBold
        property real lineOpacity: 1.0
        property string longLineMode: "scroll" // "scroll" | "shrink" | "elide"
        property bool animateScroll: false

        clip: true

        readonly property string faceFamily: capsuleWindow.resolvedFont(text)
        readonly property real naturalWidth: lineMeasure.advanceWidth
        readonly property real shrinkFactor: (longLineMode === "shrink" && naturalWidth > width && width > 1)
            ? Math.max(0.72, width / naturalWidth)
            : 1.0
        readonly property int effectivePixelSize: Math.max(9, Math.round(basePixelSize * shrinkFactor))
        readonly property real scrollStart: (rowData && rowData.words && rowData.words.length)
            ? rowData.words[0].time : (rowData ? (rowData.time || 0) : 0)
        readonly property real scrollEnd: (rowData && rowData.words && rowData.words.length)
            ? rowData.words[rowData.words.length - 1].end : (rowData ? (rowData.end || scrollStart) : 0)
        readonly property bool hasTimelineSpan: scrollEnd > scrollStart
        readonly property bool overflowScroll: longLineMode === "scroll" && animateScroll && hasTimelineSpan
            && naturalWidth > width + 2 && capsuleWindow.visible && capsuleWindow.shouldShow
        readonly property bool charStepMode: overflowScroll && capsuleWindow.performanceModeSetting
        readonly property bool smoothScrollMode: overflowScroll && !capsuleWindow.performanceModeSetting && capsuleWindow.motion
        readonly property real scrollDistance: Math.max(0, naturalWidth - width)
        readonly property point timingControls: (capsuleWindow.scrollWordTiming && rowData && rowData.words && rowData.words.length >= 2)
            ? capsuleWindow.scrollControls(rowData) : Qt.point(1/3, 2/3)

        property real scrollOffset: 0
        property int charOffset: 0
        property int maxCharOffset: 0
        property var chars: Array.from(text || "")
        readonly property string displayText: (charStepMode && charOffset > 0 && charOffset < chars.length)
            ? chars.slice(charOffset).join("")
            : text

        function recomputeCharBound() {
            const list = chars
            if (!list || list.length <= 1 || naturalWidth <= width + 2 || width <= 1) {
                maxCharOffset = 0
                return
            }
            let lo = 0, hi = list.length - 1
            while (lo < hi) {
                const mid = Math.floor((lo + hi) / 2)
                charProbe.text = list.slice(mid).join("")
                if (charProbe.advanceWidth <= width - 2) hi = mid
                else lo = mid + 1
            }
            maxCharOffset = Math.max(0, Math.min(list.length - 1, lo))
        }

        function updateFromTimeline() {
            if (!overflowScroll || !capsuleWindow.controller) return
            const pos = capsuleWindow.controller.lyricPosition
            const frac = Math.max(0, Math.min(1, (pos - scrollStart) / Math.max(1, scrollEnd - scrollStart)))
            const eased = capsuleWindow.scrollCurve(frac, timingControls)
            if (charStepMode) {
                const nextChar = Math.round(eased * maxCharOffset)
                if (nextChar !== charOffset) charOffset = nextChar
                if (scrollOffset !== 0) scrollOffset = 0
            } else if (smoothScrollMode) {
                const nextOff = scrollDistance * eased
                if (Math.abs(nextOff - scrollOffset) >= 0.25) scrollOffset = nextOff
            }
        }

        function resetScroll() {
            scrollOffset = 0
            charOffset = 0
            recomputeCharBound()
            if (overflowScroll) updateFromTimeline()
        }

        onTextChanged: resetScroll()
        onWidthChanged: resetScroll()
        onRowDataChanged: resetScroll()
        onOverflowScrollChanged: resetScroll()
        onCharStepModeChanged: resetScroll()

        TextMetrics {
            id: lineMeasure
            font.family: lLine.faceFamily
            font.pixelSize: lLine.basePixelSize
            font.weight: lLine.fontWeight
            text: lLine.text
        }

        TextMetrics {
            id: charProbe
            font.family: lLine.faceFamily
            font.pixelSize: lLine.effectivePixelSize
            font.weight: lLine.fontWeight
        }

        Timer {
            id: timelineSampleTimer
            interval: lLine.charStepMode ? 90
                : (capsuleWindow.fpsLimitEnabledSetting ? capsuleWindow.fpsFrameInterval : 16)
            repeat: true
            running: lLine.overflowScroll && (lLine.charStepMode || lLine.smoothScrollMode)
            onTriggered: lLine.updateFromTimeline()
        }

        Text {
            id: primaryCopy
            x: -lLine.scrollOffset
            anchors.verticalCenter: parent.verticalCenter
            width: lLine.smoothScrollMode ? implicitWidth : lLine.width
            text: lLine.displayText
            textFormat: Text.PlainText
            color: capsuleWindow.primaryTextColor
            opacity: lLine.lineOpacity
            font.family: lLine.faceFamily
            font.pixelSize: lLine.effectivePixelSize
            font.weight: lLine.fontWeight
            font.contextFontMerging: true
            elide: (lLine.smoothScrollMode || lLine.charStepMode) ? Text.ElideNone : Text.ElideRight
        }
    }

    Item {
        id: capsuleRoot
        anchors.centerIn: parent
        width: capsuleWindow.capsuleWidth
        height: capsuleWindow.capsuleHeight
        opacity: capsuleWindow.revealOpacity

        HoverHandler {
            id: capsuleHover
            cursorShape: capsuleController.dragging
                ? Qt.ClosedHandCursor
                : (!capsuleWindow.lockedSetting ? Qt.OpenHandCursor : Qt.PointingHandCursor)
        }

        // Capsule Fluent surface: completely transparent at rest, fades in on hover
        Rectangle {
            id: capsuleSurface
            anchors.fill: parent
            radius: 6
            color: capsuleWindow.lightTaskbar
                ? Qt.rgba(1, 1, 1, 0.502 * capsuleWindow.hoverProgress)
                : Qt.rgba(1, 1, 1, 0.078 * capsuleWindow.hoverProgress)
            border.width: 1
            border.color: capsuleWindow.lightTaskbar
                ? Qt.rgba(0, 0, 0, 0.078 * capsuleWindow.hoverProgress)
                : Qt.rgba(1, 1, 1, 0.102 * capsuleWindow.hoverProgress)
        }

        // Background mouse area for click-to-open-main, dragging (unlocked or Alt+drag), & right-click menu
        MouseArea {
            id: capsuleInteraction
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: false
            property bool dragAllowed: false
            property bool dragStarted: false
            property real pressX: 0
            property real pressY: 0

            onPressed: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    contextMenuWindow.openAt(capsuleWindow.x + mouse.x, capsuleWindow.y)
                    return
                }
                pressX = mouse.x
                pressY = mouse.y
                dragStarted = false
                dragAllowed = !capsuleWindow.lockedSetting || ((mouse.modifiers & Qt.AltModifier) !== 0)
            }

            onPositionChanged: function(mouse) {
                if (!dragAllowed || !(mouse.buttons & Qt.LeftButton)) return
                if (!dragStarted && (Math.abs(mouse.x - pressX) > 3 || Math.abs(mouse.y - pressY) > 3)) {
                    dragStarted = true
                    capsuleController.beginDrag()
                }
                if (dragStarted)
                    capsuleController.updateDrag()
            }

            onReleased: function(mouse) {
                if (dragStarted) {
                    dragStarted = false
                    capsuleController.endDrag()
                } else if (mouse.button === Qt.LeftButton && containsMouse && ((mouse.modifiers & Qt.AltModifier) === 0)) {
                    capsuleWindow.openMainRequested()
                }
                dragAllowed = false
            }

            onCanceled: {
                if (dragStarted) {
                    dragStarted = false
                    capsuleController.endDrag()
                }
                dragAllowed = false
            }
        }

        // Left cover art (scales cleanly with capsuleHeight, radius 4)
        Item {
            id: coverContainer
            x: capsuleWindow.coverMargin
            anchors.verticalCenter: parent.verticalCenter
            width: capsuleWindow.coverSize
            height: capsuleWindow.coverSize
            opacity: capsuleWindow.controller && capsuleWindow.controller.playing ? 1.0 : 0.6
            Behavior on opacity {
                enabled: capsuleWindow.effectiveMotion
                NumberAnimation {
                    duration: 150
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                id: coverFallback
                anchors.fill: parent
                radius: 4
                visible: coverImage.status !== Image.Ready
                color: capsuleWindow.lightTaskbar ? "#18000000" : "#1FFFFFFF"
                Text {
                    anchors.centerIn: parent
                    text: Icons.glyph("music")
                    font.family: capsuleWindow.iconFontFamily
                    font.pixelSize: 14
                    color: capsuleWindow.primaryTextColor
                    opacity: 0.72
                }
            }

            Rectangle {
                id: coverMask
                anchors.fill: parent
                radius: 4
                color: "#FFFFFF"
                visible: false
                layer.enabled: coverImage.visible && GraphicsInfo.api !== GraphicsInfo.Software
                layer.textureSize: Qt.size(Math.max(24, Math.ceil(width * Screen.devicePixelRatio)), Math.max(24, Math.ceil(height * Screen.devicePixelRatio)))
            }

            Image {
                id: coverImage
                anchors.fill: parent
                source: capsuleWindow.controller ? capsuleWindow.controller.phoneArtwork : ""
                sourceSize: Qt.size(Math.max(24, Math.ceil(width * Screen.devicePixelRatio)), Math.max(24, Math.ceil(height * Screen.devicePixelRatio)))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                mipmap: true
                visible: status === Image.Ready
                layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
                layer.smooth: true
                layer.textureSize: Qt.size(Math.max(24, Math.ceil(width * Screen.devicePixelRatio)), Math.max(24, Math.ceil(height * Screen.devicePixelRatio)))
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: coverMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: (!capsuleWindow.lockedSetting || capsuleController.dragging)
                    ? (capsuleController.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                    : Qt.PointingHandCursor
                property bool dragAllowed: false
                property bool dragStarted: false
                property real pressX: 0
                property real pressY: 0

                onPressed: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        contextMenuWindow.openAt(capsuleWindow.x + coverContainer.x + mouse.x, capsuleWindow.y)
                        return
                    }
                    pressX = mouse.x
                    pressY = mouse.y
                    dragStarted = false
                    dragAllowed = !capsuleWindow.lockedSetting || ((mouse.modifiers & Qt.AltModifier) !== 0)
                }

                onPositionChanged: function(mouse) {
                    if (!dragAllowed || !(mouse.buttons & Qt.LeftButton)) return
                    if (!dragStarted && (Math.abs(mouse.x - pressX) > 3 || Math.abs(mouse.y - pressY) > 3)) {
                        dragStarted = true
                        capsuleController.beginDrag()
                    }
                    if (dragStarted)
                        capsuleController.updateDrag()
                }

                onReleased: function(mouse) {
                    if (dragStarted) {
                        dragStarted = false
                        capsuleController.endDrag()
                    } else if (mouse.button === Qt.LeftButton && containsMouse && ((mouse.modifiers & Qt.AltModifier) === 0)) {
                        capsuleWindow.openMainRequested()
                    }
                    dragAllowed = false
                }

                onCanceled: {
                    if (dragStarted) {
                        dragStarted = false
                        capsuleController.endDrag()
                    }
                    dragAllowed = false
                }
            }
        }

        // Two-line text area with dynamic GPU horizontal fade before transport buttons
        Item {
            id: textArea
            x: coverContainer.x + coverContainer.width + 8
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, capsuleWindow.capsuleWidth - x - 8)
            height: Math.min(capsuleWindow.capsuleHeight - 6, 32)
            clip: true

            readonly property real buttonsLeftInText: Math.max(20, (capsuleWindow.capsuleWidth - 6 - transportRow.width) - x)
            readonly property real fadeEndUV: Math.max(0.12, Math.min(0.96, (buttonsLeftInText - 2) / Math.max(1, width)))
            readonly property real fadeStartUV: Math.max(0.02, fadeEndUV - (24.0 / Math.max(1, width)))

            layer.enabled: capsuleWindow.hoverProgress > 0.001 && GraphicsInfo.api !== GraphicsInfo.Software
            layer.smooth: true
            layer.effect: ShaderEffect {
                readonly property vector4d fade: Qt.vector4d(textArea.fadeStartUV, textArea.fadeEndUV, capsuleWindow.hoverProgress, 0.0)
                fragmentShader: "qrc:/qt/qml/DroidMediaLink/shaders/capsulefade.frag.qsb"
            }

            // Layer A: Continuous lyric roll (Original/no-translation), stationary-title single-line, or bilingual pair
            Item {
                id: lyricBlockContainer
                anchors.fill: parent
                clip: true
                opacity: capsuleWindow.lyricActive ? (1.0 - capsuleWindow.hoverProgress) : 0.0
                visible: opacity > 0.01

                readonly property int line1H: Math.round(height * 0.52)
                readonly property int line2H: height - line1H
                readonly property bool singleMode: capsuleWindow.lyricActive && capsuleWindow.lyricSubMode === "single"
                readonly property bool continuousRollMode: capsuleWindow.lyricActive && !singleMode
                    && (capsuleWindow.lyricSubMode === "original" || capsuleWindow.currentLyricTranslation.length === 0)
                readonly property bool bilingualPairMode: capsuleWindow.lyricActive && !singleMode && !continuousRollMode

                property string curL1: capsuleWindow.lyricLine1
                property string curL2: capsuleWindow.lyricLine2
                property string prevL1: ""
                property string prevL2: ""
                property bool continuousStep: false
                property real blockProgress: 1.0
                readonly property string pairKey: capsuleWindow.lyricLine1 + "\n" + capsuleWindow.lyricLine2

                onPairKeyChanged: {
                    if (!capsuleWindow.lyricActive) {
                        curL1 = capsuleWindow.lyricLine1
                        curL2 = capsuleWindow.lyricLine2
                        prevL1 = ""
                        prevL2 = ""
                        continuousStep = false
                        blockProgress = 1.0
                        return
                    }
                    if (capsuleWindow.lyricLine1 === curL1 && capsuleWindow.lyricLine2 === curL2)
                        return
                    if (capsuleWindow.effectiveMotion && capsuleWindow.visible && (curL1.length > 0 || curL2.length > 0)) {
                        const wasNext = (curL2.length > 0 && capsuleWindow.lyricLine1 === curL2)
                        prevL1 = curL1
                        prevL2 = curL2
                        curL1 = capsuleWindow.lyricLine1
                        curL2 = capsuleWindow.lyricLine2
                        continuousStep = wasNext
                        wholeBlockSlide.stop()
                        blockProgress = 0.0
                        wholeBlockSlide.start()
                    } else {
                        prevL1 = ""
                        prevL2 = ""
                        continuousStep = false
                        curL1 = capsuleWindow.lyricLine1
                        curL2 = capsuleWindow.lyricLine2
                        blockProgress = 1.0
                    }
                }

                NumberAnimation {
                    id: wholeBlockSlide
                    target: lyricBlockContainer
                    property: "blockProgress"
                    from: 0.0
                    to: 1.0
                    duration: 280
                    easing.type: Easing.OutCubic
                    onFinished: {
                        lyricBlockContainer.prevL1 = ""
                        lyricBlockContainer.prevL2 = ""
                        lyricBlockContainer.continuousStep = false
                    }
                }

                // 1) Single-line lyric mode: Line 1 (title) stationary; only Line 2 (current lyric) rolls & scrolls.
                LyricTextLine {
                    visible: lyricBlockContainer.singleMode
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: lyricBlockContainer.line1H
                    text: lyricBlockContainer.curL1
                    basePixelSize: 12
                    fontWeight: Font.DemiBold
                    lineOpacity: 1.0
                    longLineMode: "elide"
                    animateScroll: false
                }

                Item {
                    visible: lyricBlockContainer.singleMode
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: lyricBlockContainer.line2H
                    clip: true

                    LyricTextLine {
                        visible: lyricBlockContainer.prevL2.length > 0 && lyricBlockContainer.blockProgress < 0.99
                        x: 0
                        y: -lyricBlockContainer.blockProgress * parent.height
                        width: parent.width
                        height: parent.height
                        opacity: 1.0 - lyricBlockContainer.blockProgress
                        text: lyricBlockContainer.prevL2
                        basePixelSize: 11
                        fontWeight: Font.Medium
                        lineOpacity: 0.84
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: false
                    }

                    LyricTextLine {
                        x: 0
                        y: (1.0 - lyricBlockContainer.blockProgress) * parent.height
                        width: parent.width
                        height: parent.height
                        opacity: lyricBlockContainer.blockProgress
                        text: lyricBlockContainer.curL2
                        rowData: capsuleWindow.activeLyricRow
                        basePixelSize: 11
                        fontWeight: Font.Medium
                        lineOpacity: 0.84
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: lyricBlockContainer.visible && lyricBlockContainer.singleMode && !capsuleWindow.hoveredState
                    }
                }

                // 2) Continuous 3-slot lyric roll (Original mode & Translation fallback without translation):
                //    Line 2 smoothly promotes upward into Line 1 while Line 1 exits top and Line 3 enters below.
                Item {
                    visible: lyricBlockContainer.continuousRollMode
                    anchors.fill: parent
                    clip: true

                    // Exiting old Line 1
                    LyricTextLine {
                        visible: lyricBlockContainer.prevL1.length > 0 && lyricBlockContainer.blockProgress < 0.99
                        x: 0
                        y: -lyricBlockContainer.blockProgress * lyricBlockContainer.line1H
                        width: parent.width
                        height: lyricBlockContainer.line1H
                        opacity: 1.0 - lyricBlockContainer.blockProgress
                        text: lyricBlockContainer.prevL1
                        basePixelSize: 12
                        fontWeight: Font.DemiBold
                        lineOpacity: 1.0
                        longLineMode: "elide"
                        animateScroll: false
                    }

                    // Active Line 1 (promotes smoothly from Line 2 when advancing sequentially)
                    LyricTextLine {
                        x: 0
                        y: lyricBlockContainer.continuousStep
                            ? (1.0 - lyricBlockContainer.blockProgress) * lyricBlockContainer.line1H
                            : 0
                        width: parent.width
                        height: lyricBlockContainer.line1H
                        opacity: lyricBlockContainer.continuousStep ? 1.0 : lyricBlockContainer.blockProgress
                        text: lyricBlockContainer.curL1
                        rowData: capsuleWindow.activeLyricRow
                        basePixelSize: 12
                        fontWeight: Font.DemiBold
                        lineOpacity: lyricBlockContainer.continuousStep
                            ? (0.76 + 0.24 * lyricBlockContainer.blockProgress)
                            : 1.0
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: lyricBlockContainer.visible && lyricBlockContainer.continuousRollMode
                            && !capsuleWindow.hoveredState && lyricBlockContainer.blockProgress >= 0.99
                    }

                    // Next Line 2 (elided, enters smoothly from below)
                    LyricTextLine {
                        x: 0
                        y: lyricBlockContainer.continuousStep
                            ? (lyricBlockContainer.line1H + (1.0 - lyricBlockContainer.blockProgress) * lyricBlockContainer.line2H)
                            : lyricBlockContainer.line1H
                        width: parent.width
                        height: lyricBlockContainer.line2H
                        opacity: lyricBlockContainer.blockProgress
                        text: lyricBlockContainer.curL2
                        basePixelSize: 11
                        fontWeight: Font.Medium
                        lineOpacity: 0.76
                        longLineMode: "elide"
                        animateScroll: false
                    }
                }

                // 3) Bilingual pair roll (Translation mode when translation is present)
                Item {
                    visible: lyricBlockContainer.bilingualPairMode && (lyricBlockContainer.prevL1.length > 0 || lyricBlockContainer.prevL2.length > 0) && lyricBlockContainer.blockProgress < 0.99
                    x: 0
                    y: -lyricBlockContainer.blockProgress * lyricBlockContainer.height
                    width: parent.width
                    height: parent.height
                    opacity: 1.0 - lyricBlockContainer.blockProgress

                    LyricTextLine {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: lyricBlockContainer.line1H
                        text: lyricBlockContainer.prevL1
                        basePixelSize: 12
                        fontWeight: Font.DemiBold
                        lineOpacity: 1.0
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: false
                    }

                    LyricTextLine {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: lyricBlockContainer.line2H
                        text: lyricBlockContainer.prevL2
                        basePixelSize: 11
                        fontWeight: Font.Medium
                        lineOpacity: 0.84
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: false
                    }
                }

                Item {
                    visible: lyricBlockContainer.bilingualPairMode
                    x: 0
                    y: (1.0 - lyricBlockContainer.blockProgress) * lyricBlockContainer.height
                    width: parent.width
                    height: parent.height
                    opacity: lyricBlockContainer.blockProgress

                    LyricTextLine {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: lyricBlockContainer.line1H
                        text: lyricBlockContainer.curL1
                        rowData: capsuleWindow.activeLyricRow
                        basePixelSize: 12
                        fontWeight: Font.DemiBold
                        lineOpacity: 1.0
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: lyricBlockContainer.visible && lyricBlockContainer.bilingualPairMode && !capsuleWindow.hoveredState
                    }

                    LyricTextLine {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: lyricBlockContainer.line2H
                        text: lyricBlockContainer.curL2
                        rowData: capsuleWindow.activeLyricRow
                        basePixelSize: 11
                        fontWeight: Font.Medium
                        lineOpacity: 0.84
                        longLineMode: capsuleWindow.lyricLongLine
                        animateScroll: lyricBlockContainer.visible && lyricBlockContainer.bilingualPairMode && !capsuleWindow.hoveredState
                    }
                }
            }

            // Layer B: Original Song Title + Artist (always visible outside lyric mode; fades in on hover during lyric mode)
            Item {
                id: metaBlock
                anchors.fill: parent
                opacity: capsuleWindow.lyricActive ? capsuleWindow.hoverProgress : 1.0
                visible: opacity > 0.01

                // Title row: stationary with ellipsis at rest; continuous seamless double-text marquee on hover
                Item {
                    id: titleClip
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: Math.round(parent.height * 0.52)
                    clip: true

                    readonly property string titleFamily: capsuleWindow.resolvedFont(capsuleWindow.songTitleText)
                    readonly property real hoverVisibleWidth: Math.max(36, textArea.buttonsLeftInText - 6)
                    readonly property bool overflowOnHover: titleMetrics.implicitWidth > hoverVisibleWidth
                    readonly property bool hoverMarqueeBase: capsuleWindow.hoveredState && overflowOnHover
                        && capsuleWindow.visible && capsuleWindow.shouldShow && metaBlock.visible
                    readonly property bool hoverCharStep: hoverMarqueeBase && capsuleWindow.performanceModeSetting
                    readonly property bool hoverSmoothActive: hoverMarqueeBase && !capsuleWindow.performanceModeSetting && capsuleWindow.motion
                    readonly property bool hoverFpsTimer: hoverSmoothActive && capsuleWindow.fpsLimitEnabledSetting
                    readonly property bool hoverUncappedAnim: hoverSmoothActive && !capsuleWindow.fpsLimitEnabledSetting
                    readonly property real marqueeGap: 40
                    readonly property real loopDistance: titleMetrics.implicitWidth + marqueeGap
                    property real scrollOffset: 0
                    property int charOffset: 0
                    property int charPauseTicks: 0
                    property var titleChars: Array.from(capsuleWindow.songTitleText || "")
                    property real lastTickMs: 0
                    property real pauseRemainingMs: 300
                    readonly property string titleDisplayText: (hoverCharStep && charOffset > 0 && charOffset < titleChars.length)
                        ? titleChars.slice(charOffset).join("")
                        : capsuleWindow.songTitleText

                    function resetTitleMarquee() {
                        titleMarqueeAnim.stop()
                        titleReturnAnim.stop()
                        charOffset = 0
                        charPauseTicks = 0
                        lastTickMs = 0
                        pauseRemainingMs = 300
                        if (hoverUncappedAnim) {
                            scrollOffset = 0
                            titleMarqueeAnim.restart()
                        } else if (hoverFpsTimer) {
                            scrollOffset = 0
                        } else if (!hoverSmoothActive) {
                            if (scrollOffset > 0.5 && capsuleWindow.effectiveMotion && capsuleWindow.visible) {
                                titleReturnAnim.from = scrollOffset
                                titleReturnAnim.to = 0
                                titleReturnAnim.restart()
                            } else {
                                scrollOffset = 0
                            }
                        }
                    }

                    onHoverUncappedAnimChanged: resetTitleMarquee()
                    onHoverFpsTimerChanged: resetTitleMarquee()
                    onHoverCharStepChanged: resetTitleMarquee()

                    Text {
                        id: titleMetrics
                        visible: false
                        text: capsuleWindow.songTitleText
                        textFormat: Text.PlainText
                        font.family: titleClip.titleFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.contextFontMerging: true
                    }

                    Text {
                        id: titleRemainMetrics
                        visible: false
                        text: titleClip.titleDisplayText
                        textFormat: Text.PlainText
                        font.family: titleClip.titleFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.contextFontMerging: true
                    }

                    SequentialAnimation {
                        id: titleMarqueeAnim
                        loops: Animation.Infinite
                        PauseAnimation { duration: 300 }
                        NumberAnimation {
                            target: titleClip
                            property: "scrollOffset"
                            from: 0
                            to: titleClip.loopDistance
                            duration: Math.max(1800, Math.round(titleClip.loopDistance / 40.0 * 1000))
                            easing.type: Easing.Linear
                        }
                        ScriptAction { script: titleClip.scrollOffset = 0 }
                    }

                    Timer {
                        id: titleFpsTimer
                        interval: capsuleWindow.fpsFrameInterval
                        repeat: true
                        running: titleClip.hoverFpsTimer
                        onTriggered: {
                            const now = Date.now()
                            if (titleClip.lastTickMs <= 0) {
                                titleClip.lastTickMs = now
                                return
                            }
                            const dtMs = Math.min(120, Math.max(1, now - titleClip.lastTickMs))
                            titleClip.lastTickMs = now
                            if (titleClip.pauseRemainingMs > 0) {
                                titleClip.pauseRemainingMs -= dtMs
                                return
                            }
                            const next = titleClip.scrollOffset + 40.0 * (dtMs / 1000.0)
                            if (next >= titleClip.loopDistance) {
                                titleClip.scrollOffset = 0
                                titleClip.pauseRemainingMs = 300
                            } else {
                                titleClip.scrollOffset = next
                            }
                        }
                    }

                    Timer {
                        id: titleCharTimer
                        interval: 280
                        repeat: true
                        running: titleClip.hoverCharStep
                        onTriggered: {
                            if (titleClip.charOffset === 0 && titleClip.charPauseTicks < 1) {
                                titleClip.charPauseTicks += 1
                                return
                            }
                            if (titleClip.charOffset > 0 && titleRemainMetrics.implicitWidth <= titleClip.hoverVisibleWidth) {
                                if (titleClip.charPauseTicks < 2) {
                                    titleClip.charPauseTicks += 1
                                    return
                                }
                                titleClip.charOffset = 0
                                titleClip.charPauseTicks = 0
                                return
                            }
                            titleClip.charPauseTicks = 0
                            if (titleClip.charOffset + 1 < titleClip.titleChars.length)
                                titleClip.charOffset += 1
                            else
                                titleClip.charOffset = 0
                        }
                    }

                    NumberAnimation {
                        id: titleReturnAnim
                        target: titleClip
                        property: "scrollOffset"
                        duration: 160
                        easing.type: Easing.OutCubic
                    }

                    Text {
                        id: metaTitlePrimary
                        x: -titleClip.scrollOffset
                        anchors.verticalCenter: parent.verticalCenter
                        width: (capsuleWindow.hoveredState || titleClip.scrollOffset > 0.5)
                            ? implicitWidth
                            : titleClip.width
                        text: titleClip.titleDisplayText
                        textFormat: Text.PlainText
                        color: capsuleWindow.primaryTextColor
                        font.family: titleClip.titleFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.contextFontMerging: true
                        elide: (capsuleWindow.hoveredState || titleClip.scrollOffset > 0.5)
                            ? Text.ElideNone
                            : Text.ElideRight
                    }

                    Text {
                        visible: titleClip.hoverSmoothActive && titleClip.scrollOffset > 0.5
                        x: metaTitlePrimary.x + titleClip.loopDistance
                        anchors.verticalCenter: parent.verticalCenter
                        text: capsuleWindow.songTitleText
                        textFormat: Text.PlainText
                        color: capsuleWindow.primaryTextColor
                        font.family: titleClip.titleFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.contextFontMerging: true
                    }
                }

                // Artist row
                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height - titleClip.height
                    text: capsuleWindow.songArtistText
                    textFormat: Text.PlainText
                    color: capsuleWindow.primaryTextColor
                    opacity: 0.72
                    font.family: capsuleWindow.resolvedFont(capsuleWindow.songArtistText)
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    font.contextFontMerging: true
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // Win11 native solid rounded transport button
        component CapsuleIconButton: Item {
            id: btn
            property string kind: "play" // "heart" | "previous" | "play" | "pause" | "next"
            property bool filled: false
            property string accessibleLabel: ""
            property bool actionEnabled: true
            readonly property alias hovered: btnHover.hovered
            signal clicked()

            width: 26
            height: 26
            Accessible.role: Accessible.Button
            Accessible.name: accessibleLabel

            HoverHandler { id: btnHover }

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: {
                    if (!btn.actionEnabled) return "transparent"
                    if (btnMouse.pressed) return capsuleWindow.lightTaskbar ? "#20000000" : "#24FFFFFF"
                    if (btnHover.hovered) return capsuleWindow.lightTaskbar ? "#14000000" : "#18FFFFFF"
                    return "transparent"
                }
                Behavior on color { ColorAnimation { duration: capsuleWindow.motion ? 100 : 0 } }
            }

            // Solid Fluent SVG glyph (13x13, PreserveAspectFit — immune to hide/re-show RHI teardown)
            Image {
                anchors.centerIn: parent
                width: 13
                height: 13
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(26, 26)
                smooth: true
                opacity: btn.actionEnabled ? 0.96 : 0.36
                readonly property string fillHex: encodeURIComponent(capsuleWindow.primaryTextColor.toString())
                readonly property string svgBody: {
                    if (btn.kind === "heart") {
                        return btn.filled
                            ? "<path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='" + fillHex + "'/>"
                            : "<path d='M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' fill='none' stroke='" + fillHex + "' stroke-width='2.1' stroke-linecap='round' stroke-linejoin='round'/>"
                    }
                    if (btn.kind === "pause") {
                        return "<rect x='5' y='3' width='5.2' height='18' rx='2.2' fill='" + fillHex + "'/>"
                             + "<rect x='13.8' y='3' width='5.2' height='18' rx='2.2' fill='" + fillHex + "'/>"
                    }
                    if (btn.kind === "play") {
                        return "<path d='M6 3.2C6 1.9 7.44 1.12 8.56 1.8L21.3 10.6C22.3 11.28 22.3 12.72 21.3 13.4L8.56 22.2C7.44 22.88 6 22.1 6 20.8Z' fill='" + fillHex + "'/>"
                    }
                    if (btn.kind === "previous") {
                        return "<rect x='2.4' y='3.4' width='3.6' height='17.2' rx='1.8' fill='" + fillHex + "'/>"
                             + "<path d='M21.2 4.2C21.2 3.04 19.9 2.36 18.92 3L8.1 10.76C7.2 11.36 7.2 12.64 8.1 13.24L18.92 21C19.9 21.64 21.2 20.96 21.2 19.8Z' fill='" + fillHex + "'/>"
                    }
                    return "<path d='M2.8 4.2C2.8 3.04 4.1 2.36 5.08 3L15.9 10.76C16.8 11.36 16.8 12.64 15.9 13.24L5.08 21C4.1 21.64 2.8 20.96 2.8 19.8Z' fill='" + fillHex + "'/>"
                         + "<rect x='18' y='3.4' width='3.6' height='17.2' rx='1.8' fill='" + fillHex + "'/>"
                }
                source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>" + svgBody + "</svg>"
            }

            MouseArea {
                id: btnMouse
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: btn.actionEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                property bool dragAllowed: false
                property bool dragStarted: false
                property real pressX: 0
                property real pressY: 0

                onPressed: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        const pt = btn.mapToItem(capsuleRoot, mouse.x, mouse.y)
                        contextMenuWindow.openAt(capsuleWindow.x + pt.x, capsuleWindow.y)
                        return
                    }
                    pressX = mouse.x
                    pressY = mouse.y
                    dragStarted = false
                    dragAllowed = !capsuleWindow.lockedSetting || ((mouse.modifiers & Qt.AltModifier) !== 0)
                }

                onPositionChanged: function(mouse) {
                    if (!dragAllowed || !(mouse.buttons & Qt.LeftButton)) return
                    if (!dragStarted && (Math.abs(mouse.x - pressX) > 3 || Math.abs(mouse.y - pressY) > 3)) {
                        dragStarted = true
                        capsuleController.beginDrag()
                    }
                    if (dragStarted)
                        capsuleController.updateDrag()
                }

                onReleased: function(mouse) {
                    if (dragStarted) {
                        dragStarted = false
                        capsuleController.endDrag()
                    } else if (mouse.button === Qt.LeftButton && containsMouse && btn.actionEnabled && ((mouse.modifiers & Qt.AltModifier) === 0)) {
                        btn.clicked()
                    }
                    dragAllowed = false
                }

                onCanceled: {
                    if (dragStarted) {
                        dragStarted = false
                        capsuleController.endDrag()
                    }
                    dragAllowed = false
                }
            }
        }

        Row {
            id: transportRow
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            opacity: capsuleWindow.hoverProgress
            visible: opacity > 0.01
            enabled: capsuleWindow.hoverProgress > 0.5
            transform: Translate { x: (1.0 - capsuleWindow.hoverProgress) * 4.0 }

            CapsuleIconButton {
                id: favBtn
                objectName: "capsuleFavoriteButton"
                visible: capsuleWindow.supports("favorite")
                kind: "heart"
                filled: capsuleWindow.isFavorited
                accessibleLabel: capsuleWindow.isFavorited
                    ? qsTranslate("Main", "Remove from favorites")
                    : qsTranslate("Main", "Add to favorites")
                actionEnabled: visible
                onClicked: {
                    if (capsuleWindow.controller.favoritePending) return
                    capsuleWindow.controller.command("favorite", capsuleWindow.isFavorited ? 0 : 1)
                }
            }

            CapsuleIconButton {
                id: prevBtn
                objectName: "capsulePrevButton"
                kind: "previous"
                accessibleLabel: qsTranslate("Main", "Previous")
                actionEnabled: capsuleWindow.supports("previous")
                onClicked: capsuleWindow.controller.command("previous")
            }

            CapsuleIconButton {
                id: playBtn
                objectName: "capsulePlayButton"
                kind: capsuleWindow.controller && capsuleWindow.controller.playing ? "pause" : "play"
                accessibleLabel: capsuleWindow.controller && capsuleWindow.controller.playing
                    ? qsTranslate("Main", "Pause")
                    : qsTranslate("Main", "Play")
                actionEnabled: capsuleWindow.controller && capsuleWindow.controller.online
                    && (capsuleWindow.supports("play") || capsuleWindow.supports("pause"))
                onClicked: capsuleWindow.controller.command(capsuleWindow.controller.playing ? "pause" : "play")
            }

            CapsuleIconButton {
                id: nextBtn
                objectName: "capsuleNextButton"
                kind: "next"
                accessibleLabel: qsTranslate("Main", "Next")
                actionEnabled: capsuleWindow.supports("next")
                onClicked: capsuleWindow.controller.command("next")
            }
        }

        // Accent dashed border when dragging or unlocked
        Canvas {
            id: dragOutline
            anchors.fill: parent
            visible: capsuleController.dragging || (!capsuleWindow.lockedSetting && capsuleWindow.hoveredState)
            opacity: capsuleController.dragging ? 0.95 : 0.65
            onVisibleChanged: if (visible) requestPaint()
            onWidthChanged: if (visible) requestPaint()
            onHeightChanged: if (visible) requestPaint()
            property color strokeCol: capsuleWindow.accent
            onStrokeColChanged: if (visible) requestPaint()

            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.save()
                ctx.strokeStyle = strokeCol.toString()
                ctx.lineWidth = 1.5
                ctx.setLineDash([4, 3])
                var r = 6
                var inset = 1
                var w = width - inset * 2
                var h = height - inset * 2
                ctx.beginPath()
                ctx.moveTo(inset + r, inset)
                ctx.lineTo(inset + w - r, inset)
                ctx.arcTo(inset + w, inset, inset + w, inset + r, r)
                ctx.lineTo(inset + w, inset + h - r)
                ctx.arcTo(inset + w, inset + h, inset + w - r, inset + h, r)
                ctx.lineTo(inset + r, inset + h)
                ctx.arcTo(inset, inset + h, inset, inset + h - r, r)
                ctx.lineTo(inset, inset + r)
                ctx.arcTo(inset, inset, inset + r, inset, r)
                ctx.closePath()
                ctx.stroke()
                ctx.restore()
            }
        }
    }

    // Independent unclipped Win11 Fluent context menu popup window
    Window {
        id: contextMenuWindow
        objectName: "taskbarCapsuleMenu"
        width: 188
        height: menuColumn.implicitHeight + 12
        visible: false
        color: "transparent"
        flags: Qt.Popup | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        transientParent: null

        function openAt(px, py) {
            var targetX = Math.round(px - width * 0.5)
            var targetY = Math.round(py - height - 8)
            var scr = capsuleWindow.screen
            if (scr) {
                targetX = Math.max(scr.virtualX + 6, Math.min(scr.virtualX + scr.width - width - 6, targetX))
                if (targetY < scr.virtualY + 6)
                    targetY = Math.round(py + capsuleWindow.height + 8)
                targetY = Math.max(scr.virtualY + 6, Math.min(scr.virtualY + scr.height - height - 6, targetY))
            }
            x = targetX
            y = targetY
            show()
            raise()
            requestActivate()
        }

        onActiveChanged: if (visible && !active) hide()

        Shortcut {
            sequence: "Escape"
            enabled: contextMenuWindow.visible
            onActivated: contextMenuWindow.hide()
        }

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: capsuleWindow.lightTaskbar ? "#F5F7FA" : "#26282E"
            border.width: 1
            border.color: capsuleWindow.lightTaskbar ? "#22000000" : "#24FFFFFF"

            component MenuRow: Item {
                id: itemRow
                property string label: ""
                property string iconName: ""
                property bool checked: false
                property bool indented: false
                signal triggered()

                Layout.fillWidth: true
                implicitHeight: 30

                HoverHandler { id: rowHover }

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    radius: 5
                    color: rowHover.hovered
                        ? (capsuleWindow.lightTaskbar ? "#12000000" : "#16FFFFFF")
                        : "transparent"
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: itemRow.indented ? 22 : 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Text {
                        Layout.preferredWidth: 14
                        text: itemRow.checked ? Icons.glyph("check") : (itemRow.iconName ? Icons.glyph(itemRow.iconName) : "")
                        font.family: capsuleWindow.iconFontFamily
                        font.pixelSize: 13
                        color: itemRow.checked ? capsuleWindow.accent : capsuleWindow.primaryTextColor
                        opacity: itemRow.checked ? 1.0 : 0.78
                    }

                    Text {
                        Layout.fillWidth: true
                        text: itemRow.label
                        textFormat: Text.PlainText
                        color: capsuleWindow.primaryTextColor
                        font.family: "Microsoft YaHei UI"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        contextMenuWindow.hide()
                        itemRow.triggered()
                    }
                }
            }

            component MenuSeparator: Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.topMargin: 3
                Layout.bottomMargin: 3
                implicitHeight: 1
                color: capsuleWindow.lightTaskbar ? "#16000000" : "#18FFFFFF"
            }

            ColumnLayout {
                id: menuColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 6
                spacing: 1

                MenuRow {
                    visible: capsuleWindow.supports("favorite")
                    label: capsuleWindow.isFavorited
                        ? qsTranslate("Main", "Remove from favorites")
                        : qsTranslate("Main", "Add to favorites")
                    iconName: "heart"
                    checked: capsuleWindow.isFavorited
                    onTriggered: {
                        if (capsuleWindow.controller.favoritePending) return
                        capsuleWindow.controller.command("favorite", capsuleWindow.isFavorited ? 0 : 1)
                    }
                }

                MenuSeparator { visible: capsuleWindow.supports("favorite") }

                MenuRow {
                    label: qsTranslate("Main", "Lyric mode")
                    iconName: "captions"
                    checked: capsuleWindow.lyricModeEnabled
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/lyricMode", !capsuleWindow.lyricModeEnabled)
                }

                MenuRow {
                    visible: capsuleWindow.lyricModeEnabled
                    indented: true
                    label: qsTranslate("Main", "Original mode")
                    checked: capsuleWindow.lyricSubMode === "original"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/lyricSubMode", "original")
                }

                MenuRow {
                    visible: capsuleWindow.lyricModeEnabled
                    indented: true
                    label: qsTranslate("Main", "Translation mode")
                    checked: capsuleWindow.lyricSubMode === "translation"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/lyricSubMode", "translation")
                }

                MenuRow {
                    visible: capsuleWindow.lyricModeEnabled
                    indented: true
                    label: qsTranslate("Main", "Single-line mode")
                    checked: capsuleWindow.lyricSubMode === "single"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/lyricSubMode", "single")
                }

                MenuSeparator {}

                MenuRow {
                    label: capsuleWindow.lockedSetting
                        ? qsTranslate("Main", "Unlock position")
                        : qsTranslate("Main", "Lock position")
                    iconName: capsuleWindow.lockedSetting ? "lock-open" : "lock"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/locked", !capsuleWindow.lockedSetting)
                }

                MenuSeparator {}

                MenuRow {
                    label: qsTranslate("Main", "Anchor left")
                    checked: capsuleWindow.anchorSetting === "left"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/anchor", "left")
                }

                MenuRow {
                    label: qsTranslate("Main", "Anchor center")
                    checked: capsuleWindow.anchorSetting === "center"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/anchor", "center")
                }

                MenuRow {
                    label: qsTranslate("Main", "Anchor right")
                    checked: capsuleWindow.anchorSetting === "right"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/anchor", "right")
                }

                MenuSeparator {}

                MenuRow {
                    label: qsTranslate("Main", "More settings")
                    iconName: "settings"
                    onTriggered: capsuleWindow.settingsRequested()
                }

                MenuRow {
                    label: qsTranslate("Main", "Reset position")
                    iconName: "rotate-ccw"
                    onTriggered: capsuleWindow.resetPosition()
                }

                MenuRow {
                    label: qsTranslate("Main", "Hide capsule")
                    iconName: "eye-off"
                    onTriggered: capsuleWindow.controller.setSetting("taskbarCapsule/enabled", false)
                }
            }
        }
    }
}
