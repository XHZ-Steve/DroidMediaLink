pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../components/Motion.js" as Motion

Item {
    id: coverViewer
    objectName: "coverViewer"
    required property var tokens
    required property Item overlayRoot
    property Item sourceArtworkItem: null
    property string artworkSource: ""
    property real cornerRadius: 0
    property bool motion: true
    property real interfaceMotionRate: 1
    property bool escapeBlocked: false

    anchors.fill: parent
    z: 25
    visible: active || closing
    Accessible.role: Accessible.Dialog
    Accessible.name: qsTranslate("Main", "Cover")

    property bool active: false
    property bool closing: false
    property real progress: 0
    property real dimProgress: 0
    property rect fromRect: Qt.rect(0, 0, 100, 100)

    readonly property real maxW: Math.max(120, width - 96)
    readonly property real maxH: Math.max(120, height - 96)
    readonly property real imgW: viewerImage.implicitWidth > 0 ? viewerImage.implicitWidth : maxW
    readonly property real imgH: viewerImage.implicitHeight > 0 ? viewerImage.implicitHeight : maxH
    readonly property real fitScale: Math.min(1, maxW / Math.max(1, imgW), maxH / Math.max(1, imgH))
    readonly property real targetW: Math.max(1, Math.round(imgW * fitScale))
    readonly property real targetH: Math.max(1, Math.round(imgH * fitScale))
    readonly property rect targetRect: Qt.rect((width - targetW) / 2, (height - targetH) / 2, targetW, targetH)

    function duration(ms) {
        return motion ? Motion.duration(ms, interfaceMotionRate) : 0
    }

    function mappedCoverRect() {
        const art = sourceArtworkItem
        if (!art || !overlayRoot) return Qt.rect((width - 200) / 2, (height - 200) / 2, 200, 200)
        const tl = art.mapToItem(overlayRoot, 0, 0)
        const br = art.mapToItem(overlayRoot, art.width, art.height)
        return Qt.rect(tl.x, tl.y, Math.max(1, br.x - tl.x), Math.max(1, br.y - tl.y))
    }

    function open() {
        if (!artworkSource.length) return
        viewerOpenAnim.stop()
        viewerCloseAnim.stop()
        fromRect = mappedCoverRect()
        closing = false
        active = true
        if (!motion) {
            progress = 1
            dimProgress = 1
            return
        }
        progress = 0
        dimProgress = 0
        viewerOpenAnim.start()
    }

    function close() {
        if (!active || closing) return
        fromRect = mappedCoverRect()
        viewerOpenAnim.stop()
        active = false
        if (!motion) {
            closing = false
            progress = 0
            dimProgress = 0
            return
        }
        closing = true
        viewerCloseAnim.start()
    }

    ParallelAnimation {
        id: viewerOpenAnim
        NumberAnimation {
            target: coverViewer; property: "progress"; from: 0; to: 1
            duration: coverViewer.duration(380)
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decelerate
        }
        NumberAnimation {
            target: coverViewer; property: "dimProgress"; from: 0; to: 1
            duration: coverViewer.duration(240)
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: viewerCloseAnim
        ParallelAnimation {
            NumberAnimation {
                target: coverViewer; property: "progress"; to: 0
                duration: coverViewer.duration(240)
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.accelerate
            }
            NumberAnimation {
                target: coverViewer; property: "dimProgress"; to: 0
                duration: coverViewer.duration(200)
                easing.type: Easing.OutCubic
            }
        }
        ScriptAction { script: coverViewer.closing = false }
    }

    Rectangle {
        anchors.fill: parent
        color: coverViewer.tokens.base
        opacity: 0.78 * coverViewer.dimProgress
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: coverViewer.close()
    }

    Item {
        id: viewerBox
        x: coverViewer.fromRect.x + (coverViewer.targetRect.x - coverViewer.fromRect.x) * coverViewer.progress
        y: coverViewer.fromRect.y + (coverViewer.targetRect.y - coverViewer.fromRect.y) * coverViewer.progress
        width: Math.max(1, coverViewer.fromRect.width + (coverViewer.targetRect.width - coverViewer.fromRect.width) * coverViewer.progress)
        height: Math.max(1, coverViewer.fromRect.height + (coverViewer.targetRect.height - coverViewer.fromRect.height) * coverViewer.progress)

        RectangularShadow {
            anchors.fill: parent
            visible: viewerImage.status === Image.Ready && coverViewer.dimProgress > 0.05
            offset: Qt.vector2d(0, 14)
            blur: 36
            radius: Math.max(4, Math.min(coverViewer.cornerRadius, width / 2, height / 2))
            color: Qt.rgba(0, 0, 0, 0.42 * coverViewer.dimProgress)
        }

        Image {
            id: viewerImage
            objectName: "coverViewerImage"
            anchors.fill: parent
            source: coverViewer.visible ? coverViewer.artworkSource : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
            layer.enabled: coverViewer.cornerRadius > 0 && visible && GraphicsInfo.api !== GraphicsInfo.Software
            layer.smooth: true
            layer.textureSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
            layer.effect: ShaderEffect {
                property var source
                property vector2d extent: Qt.vector2d(viewerImage.width, viewerImage.height)
                property vector2d artworkExtent: Qt.vector2d(viewerImage.paintedWidth, viewerImage.paintedHeight)
                property real radius: Math.min(coverViewer.cornerRadius, viewerImage.paintedWidth / 2, viewerImage.paintedHeight / 2)
                fragmentShader: "qrc:/qt/qml/DroidMediaLink/shaders/covermask.frag.qsb"
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: coverViewer.visible && !coverViewer.escapeBlocked
        onActivated: coverViewer.close()
    }
}
