pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import DroidMediaLink 1.0 as NativeFrame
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

    readonly property int capsuleWidth: 230
    readonly property int capsuleHeight: 40
    readonly property bool enabledSetting: pref("taskbarCapsule/enabled", false) === true
    readonly property string anchorSetting: String(pref("taskbarCapsule/anchor", "left"))
    readonly property int offsetXSetting: Number(pref("taskbarCapsule/offsetX", 0))
    readonly property int offsetYSetting: Number(pref("taskbarCapsule/offsetY", 0))
    readonly property bool lockedSetting: pref("taskbarCapsule/locked", true) === true
    readonly property bool lightTaskbar: capsuleController.systemUsesLightTheme
    readonly property bool shouldShow: enabledSetting && !capsuleController.shouldAutoHide
    readonly property color primaryTextColor: lightTaskbar ? "#1A1A1A" : "#FFFFFF"
    readonly property bool controlsHovered: prevBtn.hovered || playBtn.hovered || nextBtn.hovered
    readonly property bool hoveredState: previewHover || capsuleHover.hovered || controlsHovered || capsuleController.dragging || contextMenuWindow.visible

    property real hoverProgress: hoveredState ? 1 : 0
    property real revealOpacity: 0

    Behavior on hoverProgress {
        NumberAnimation {
            duration: capsuleWindow.motion ? 150 : 0
            easing.type: Easing.OutCubic
        }
    }

    Behavior on revealOpacity {
        NumberAnimation {
            duration: capsuleWindow.motion ? 180 : 0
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
            if (!motion) {
                hideAfterFade.stop()
                capsuleWindow.hide()
            } else if (capsuleWindow.visible) {
                hideAfterFade.restart()
            }
        }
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
    onShouldShowChanged: syncVisibility()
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
        onDragFinished: function(newOffsetX, newOffsetY) {
            if (!capsuleWindow.controller) return
            capsuleWindow.controller.setSetting("taskbarCapsule/offsetX", newOffsetX)
            capsuleWindow.controller.setSetting("taskbarCapsule/offsetY", newOffsetY)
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

        // Background mouse area for dragging (unlocked or Alt+drag) & right-click menu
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

        // Left cover art (28x28, radius 4, margin 6)
        Item {
            id: coverContainer
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 28
            height: 28
            opacity: capsuleWindow.controller && capsuleWindow.controller.playing ? 1.0 : 0.6
            Behavior on opacity {
                NumberAnimation {
                    duration: capsuleWindow.motion ? 150 : 0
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
                layer.enabled: true
            }

            Image {
                id: coverImage
                anchors.fill: parent
                source: capsuleWindow.controller ? capsuleWindow.controller.artwork : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                mipmap: true
                visible: status === Image.Ready
                layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
                layer.smooth: true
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

        // Two-line text area (title + artist) with GPU horizontal fade-out before the 3 transport buttons.
        // Buttons occupy capsule x=[142..224], i.e. textArea x=[100..180].
        // Fade runs from x=72 (0.40) to x=97 (0.54); x=[97..180] is strictly alpha=0.0 on hover.
        Item {
            id: textArea
            x: 42
            anchors.verticalCenter: parent.verticalCenter
            width: capsuleWindow.capsuleWidth - 42 - 8
            height: 30
            clip: true

            layer.enabled: capsuleWindow.hoverProgress > 0.001 && GraphicsInfo.api !== GraphicsInfo.Software
            layer.smooth: true
            layer.effect: ShaderEffect {
                readonly property vector4d fade: Qt.vector4d(0.40, 0.54, capsuleWindow.hoverProgress, 0.0)
                fragmentShader: "qrc:/qt/qml/DroidMediaLink/shaders/capsulefade.frag.qsb"
            }

            // Title row: stationary with ellipsis at rest; continuous seamless double-text marquee on hover
            Item {
                id: titleClip
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 16
                clip: true

                readonly property string titleString: (capsuleWindow.controller && capsuleWindow.controller.title)
                    ? capsuleWindow.controller.title
                    : qsTranslate("Main", "No media")
                readonly property real hoverVisibleWidth: Math.max(40, textArea.width - 88)
                readonly property bool overflowOnHover: titleMetrics.implicitWidth > hoverVisibleWidth
                readonly property bool hoverMarqueeActive: capsuleWindow.hoveredState && overflowOnHover
                    && capsuleWindow.visible && capsuleWindow.motion
                readonly property real marqueeGap: 40
                readonly property real loopDistance: titleMetrics.implicitWidth + marqueeGap
                property real scrollOffset: 0

                onTitleStringChanged: {
                    marqueeAnim.stop()
                    returnToStartAnim.stop()
                    scrollOffset = 0
                    if (hoverMarqueeActive)
                        marqueeAnim.restart()
                }

                onHoverMarqueeActiveChanged: {
                    if (hoverMarqueeActive) {
                        returnToStartAnim.stop()
                        scrollOffset = 0
                        marqueeAnim.restart()
                    } else {
                        marqueeAnim.stop()
                        if (scrollOffset > 0.5 && capsuleWindow.motion && capsuleWindow.visible) {
                            returnToStartAnim.from = scrollOffset
                            returnToStartAnim.to = 0
                            returnToStartAnim.restart()
                        } else {
                            returnToStartAnim.stop()
                            scrollOffset = 0
                        }
                    }
                }

                Text {
                    id: titleMetrics
                    visible: false
                    text: titleClip.titleString
                    textFormat: Text.PlainText
                    font.family: "Segoe UI Variable Text"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                SequentialAnimation {
                    id: marqueeAnim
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

                NumberAnimation {
                    id: returnToStartAnim
                    target: titleClip
                    property: "scrollOffset"
                    duration: 160
                    easing.type: Easing.OutCubic
                }

                Text {
                    id: titlePrimary
                    x: -titleClip.scrollOffset
                    anchors.verticalCenter: parent.verticalCenter
                    width: (capsuleWindow.hoveredState || titleClip.scrollOffset > 0.5)
                        ? implicitWidth
                        : titleClip.width
                    text: titleClip.titleString
                    textFormat: Text.PlainText
                    color: capsuleWindow.primaryTextColor
                    font.family: "Segoe UI Variable Text"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: (capsuleWindow.hoveredState || titleClip.scrollOffset > 0.5)
                        ? Text.ElideNone
                        : Text.ElideRight
                }

                Text {
                    id: titleSecondary
                    visible: titleClip.hoverMarqueeActive || titleClip.scrollOffset > 0.5
                    x: titlePrimary.x + titleClip.loopDistance
                    anchors.verticalCenter: parent.verticalCenter
                    text: titleClip.titleString
                    textFormat: Text.PlainText
                    color: capsuleWindow.primaryTextColor
                    font.family: "Segoe UI Variable Text"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
            }

            // Artist row (strictly artist only, no status suffix)
            Text {
                id: artistLabel
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 14
                text: capsuleWindow.controller ? capsuleWindow.controller.artist : ""
                textFormat: Text.PlainText
                color: capsuleWindow.primaryTextColor
                opacity: 0.65
                font.family: "Segoe UI Variable Text"
                font.pixelSize: 11
                font.weight: Font.Normal
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
        }

        // Win11 native solid rounded transport button
        component CapsuleIconButton: Item {
            id: btn
            property string kind: "play" // "previous" | "play" | "pause" | "next"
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

            // Solid Fluent SVG glyph (12x12, rasterized at 24x24 — immune to hide/re-show RHI teardown)
            Image {
                anchors.centerIn: parent
                width: 12
                height: 12
                sourceSize: Qt.size(24, 24)
                smooth: true
                opacity: btn.actionEnabled ? 0.96 : 0.36
                readonly property string fillHex: encodeURIComponent(capsuleWindow.primaryTextColor.toString())
                readonly property string svgBody: {
                    if (btn.kind === "pause") {
                        return "<rect x='2.5' y='1.5' width='2.8' height='9' rx='1.1' fill='" + fillHex + "'/>"
                             + "<rect x='6.7' y='1.5' width='2.8' height='9' rx='1.1' fill='" + fillHex + "'/>"
                    }
                    if (btn.kind === "play") {
                        return "<path d='M3.0 1.6C3.0 0.95 3.72 0.56 4.28 0.9L10.65 5.3C11.15 5.64 11.15 6.36 10.65 6.7L4.28 11.1C3.72 11.44 3.0 11.05 3.0 10.4Z' fill='" + fillHex + "'/>"
                    }
                    if (btn.kind === "previous") {
                        return "<rect x='1.2' y='1.7' width='1.8' height='8.6' rx='0.9' fill='" + fillHex + "'/>"
                             + "<path d='M10.6 2.1C10.6 1.52 9.95 1.18 9.46 1.5L4.05 5.38C3.6 5.68 3.6 6.32 4.05 6.62L9.46 10.5C9.95 10.82 10.6 10.48 10.6 9.9Z' fill='" + fillHex + "'/>"
                    }
                    return "<path d='M1.4 2.1C1.4 1.52 2.05 1.18 2.54 1.5L7.95 5.38C8.4 5.68 8.4 6.32 7.95 6.62L2.54 10.5C2.05 10.82 1.4 10.48 1.4 9.9Z' fill='" + fillHex + "'/>"
                         + "<rect x='9.0' y='1.7' width='1.8' height='8.6' rx='0.9' fill='" + fillHex + "'/>"
                }
                source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12'>" + svgBody + "</svg>"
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
        width: 176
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
                    anchors.leftMargin: 12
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
                        font.family: "Segoe UI Variable Text"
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
