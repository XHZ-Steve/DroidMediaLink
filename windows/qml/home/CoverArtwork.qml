pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import "../components"

Item {
    id: cover
    signal activated()
    signal contextRequested(real x, real y)
    property string actionText:qsTr("Switch layout")
    property color ambientColor:"#527a9c"
    property real cornerRadius:0
    property real rasterScale:1
    property Item hintSource:null
    property bool light:false
    property bool liquidHints:true
    property url source
    property bool motion: true
    property int transitionDuration:340
    property bool hoverTiltEnabled: true
    property real hoverTiltStrength: 1.0
    property real baseTiltAngle: 0
    property real baseTiltDirection: 0
    property bool materialEnabled: true
    property real sheenIntensity: 0.36
    property real sheenRoughness: 0.58
    property real lightAngle: 315
    property real lightElevation: 48
    property real shadowIntensity: 0.34
    property real shadowBlur: 32
    property real shadowOffsetY: 12
    property int front: 0
    property int retryAttempts:0
    property real pointerNX: 0
    property real pointerNY: 0
    property bool pointerActive: false
    readonly property real baseDirRad: baseTiltDirection * Math.PI / 180.0
    readonly property real baseTiltX: -Math.sin(baseDirRad) * baseTiltAngle
    readonly property real baseTiltY: Math.cos(baseDirRad) * baseTiltAngle
    readonly property real maxHoverAngle: 9.0 * Math.max(0.2, Math.min(2.0, hoverTiltStrength))
    readonly property real targetTiltX: baseTiltX + (hoverTiltEnabled && pointerActive ? -pointerNY * maxHoverAngle : 0)
    readonly property real targetTiltY: baseTiltY + (hoverTiltEnabled && pointerActive ? pointerNX * maxHoverAngle : 0)
    property real tiltX: targetTiltX
    property real tiltY: targetTiltY
    readonly property bool isTilted: Math.abs(tiltX) > 0.01 || Math.abs(tiltY) > 0.01
    Behavior on tiltX { enabled: cover.motion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on tiltY { enabled: cover.motion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    function perspectiveTiltMatrix(rxDeg, ryDeg, w, h) {
        if ((Math.abs(rxDeg) < 0.01 && Math.abs(ryDeg) < 0.01) || w <= 1 || h <= 1)
            return Qt.matrix4x4()
        const ox = w * 0.5
        const oy = h * 0.5
        const persp = Math.max(620, Math.max(w, h) * 2.2)
        const k = -1.0 / persp
        const rx = rxDeg * Math.PI / 180.0
        const ry = ryDeg * Math.PI / 180.0
        const sx = Math.sin(rx), cx = Math.cos(rx)
        const sy = Math.sin(ry), cy = Math.cos(ry)
        const r00 = cy,       r01 = 0,  r02 = sy
        const r10 = sx * sy,  r11 = cx, r12 = -sx * cy
        const r20 = -cx * sy, r21 = sx, r22 = cx * cy
        const m11 = r00 + ox * k * r20, m12 = r01 + ox * k * r21, m13 = r02 + ox * k * r22
        const m21 = r10 + oy * k * r20, m22 = r11 + oy * k * r21, m23 = r12 + oy * k * r22
        const m41 = k * r20,            m42 = k * r21,            m43 = k * r22
        const m14 = ox - m11 * ox - m12 * oy
        const m24 = oy - m21 * ox - m22 * oy
        const m44 = 1.0 - m41 * ox - m42 * oy
        return Qt.matrix4x4(
            m11, m12, m13, m14,
            m21, m22, m23, m24,
            0,   0,   1,   0,
            m41, m42, m43, m44
        )
    }
    Timer{id:reloadRetry;interval:Math.min(4000,300*Math.pow(2,cover.retryAttempts));onTriggered:{const next=cover.front===0?b:a;next.source="";cover.load()}}
    function retryFailed(){if(retryAttempts>=3)return;++retryAttempts;reloadRetry.restart()}
    property url pending
    property real blend:1
    readonly property bool ready:a.status===Image.Ready||b.status===Image.Ready
    function present(index) {
        if(front===index)return
        fade.stop();front=index;blend=motion?0:1
        if(motion)fade.start()
    }
    function load() {
        if(!source.toString().length) {a.source="";b.source="";return}
        var current=front===0?a:b
        if(current.source.toString()===source.toString())return
        pending=source
        var next=front===0?b:a
        if(next.source===source && next.status===Image.Ready)present(front===0?1:0)
        else next.source=source
    }
    onSourceChanged:{retryAttempts=0;reloadRetry.stop();load()}
    // Keep the outgoing image opaque underneath; opposing alpha animations
    // would expose the background and darken the cover halfway through a fade.
    Item {
        id: cardStage
        anchors.fill: parent
        transform: Matrix4x4 { matrix: cover.perspectiveTiltMatrix(cover.tiltX, cover.tiltY, cover.width, cover.height) }

        // Soft ambient color aura behind the cover for suspended 3D atmosphere
        RectangularShadow {
            anchors.fill: parent
            visible: cover.ready && cover.shadowIntensity > 0.005
            offset: Qt.vector2d(-cover.tiltY * 0.4, cover.shadowOffsetY * 0.55 + cover.tiltX * 0.4)
            blur: Math.min(96, cover.shadowBlur * 1.45)
            spread: 4
            radius: Math.max(4, Math.min(cover.cornerRadius, width / 2, height / 2))
            color: Qt.rgba(cover.ambientColor.r, cover.ambientColor.g, cover.ambientColor.b, cover.shadowIntensity * (cover.light ? 0.20 : 0.42))
        }
        // Deep grounded drop shadow for crisp physical depth separation
        RectangularShadow {
            anchors.fill: parent
            visible: cover.ready && cover.shadowIntensity > 0.005
            offset: Qt.vector2d(-cover.tiltY * 0.85, cover.shadowOffsetY + cover.tiltX * 0.85)
            blur: cover.shadowBlur
            radius: Math.max(4, Math.min(cover.cornerRadius, width / 2, height / 2))
            color: Qt.rgba(0.02, 0.03, 0.06, cover.shadowIntensity * (cover.light ? 0.52 : 0.92))
        }
        Item {
            id: artworkContent
            anchors.fill: parent
            ArtworkImage {
                id: a
                visible: cover.front === 0 || cover.blend < 1
                z: cover.front === 0 ? 1 : 0
                opacity: cover.front === 0 ? cover.blend : 1
                onStatusChanged: if (status === Image.Ready && source === cover.pending) { cover.retryAttempts = 0; reloadRetry.stop(); cover.present(0) } else if (status === Image.Error && source === cover.pending) cover.retryFailed()
            }
            ArtworkImage {
                id: b
                visible: cover.front === 1 || cover.blend < 1
                z: cover.front === 1 ? 1 : 0
                opacity: cover.front === 1 ? cover.blend : 1
                onStatusChanged: if (status === Image.Ready && source === cover.pending) { cover.retryAttempts = 0; reloadRetry.stop(); cover.present(1) } else if (status === Image.Error && source === cover.pending) cover.retryFailed()
            }
            ShaderEffect {
                id: frostedSheen
                anchors.fill: parent
                z: 2
                visible: cover.ready && cover.materialEnabled && cover.sheenIntensity > 0.005 && GraphicsInfo.api !== GraphicsInfo.Software
                readonly property Image activeImg: cover.front === 0 ? a : b
                property vector4d geometry: Qt.vector4d(
                    width, height,
                    Math.max(1, activeImg.paintedWidth),
                    Math.max(1, activeImg.paintedHeight)
                )
                property vector4d tiltLight: Qt.vector4d(
                    cover.tiltX * Math.PI / 180.0,
                    cover.tiltY * Math.PI / 180.0,
                    cover.lightAngle * Math.PI / 180.0,
                    cover.lightElevation * Math.PI / 180.0
                )
                property vector4d material: Qt.vector4d(
                    cover.cornerRadius,
                    cover.sheenIntensity,
                    cover.sheenRoughness,
                    Screen.devicePixelRatio * cover.rasterScale
                )
                fragmentShader: "qrc:/qt/qml/DroidMediaLink/shaders/coversheen.frag.qsb"
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !cover.ready
            text: "♪"
            font.family: "Segoe UI"
            font.pixelSize: Math.max(40, Math.min(80, cover.width * .2))
            color: cover.ambientColor
            opacity: .5
        }
    }
    component ArtworkImage: Image {
        id:picture
        anchors.fill:parent
        asynchronous:true;smooth:true;mipmap:true;retainWhileLoading:true
        fillMode:Image.PreserveAspectFit
        layer.enabled:(cover.cornerRadius>0||cover.isTilted)&&visible&&GraphicsInfo.api!==GraphicsInfo.Software
        layer.smooth:true
        layer.textureSize:Qt.size(Math.ceil(width*Screen.devicePixelRatio*cover.rasterScale),Math.ceil(height*Screen.devicePixelRatio*cover.rasterScale))
        layer.effect:ShaderEffect {
            property var source
            property vector2d extent:Qt.vector2d(picture.width,picture.height)
            property vector2d artworkExtent:Qt.vector2d(picture.paintedWidth,picture.paintedHeight)
            property real radius:Math.min(cover.cornerRadius,picture.paintedWidth/2,picture.paintedHeight/2)
            fragmentShader:"qrc:/qt/qml/DroidMediaLink/shaders/covermask.frag.qsb"
        }
    }
    HoverHandler {
        id: tiltHover
        enabled: cover.hoverTiltEnabled && cover.ready
        onPointChanged: {
            if (!hovered || cover.width <= 1 || cover.height <= 1) return
            cover.pointerNX = Math.max(-1, Math.min(1, (point.position.x / cover.width) * 2.0 - 1.0))
            cover.pointerNY = Math.max(-1, Math.min(1, (point.position.y / cover.height) * 2.0 - 1.0))
            cover.pointerActive = true
        }
        onHoveredChanged: {
            if (!hovered) {
                cover.pointerActive = false
                cover.pointerNX = 0
                cover.pointerNY = 0
            }
        }
    }
    Button{
        id:layoutSwitch;objectName:"coverLayoutSwitch";anchors.fill:parent;text:cover.actionText;Accessible.name:text;hoverEnabled:true
        background:Rectangle{color:"transparent";radius:Math.max(4,Math.min(cover.cornerRadius,width/2,height/2));border.width:parent.visualFocus?2:0;border.color:cover.ambientColor}
        contentItem:Item{}
        onClicked:cover.activated()
        Keys.onMenuPressed:cover.contextRequested(width/2,height/2)
        Keys.onPressed:function(event){if(event.key===Qt.Key_F10&&(event.modifiers&Qt.ShiftModifier)){event.accepted=true;cover.contextRequested(width/2,height/2)}}
        GlassHint {
            parent:layoutSwitch;visible:layoutSwitch.hovered;text:layoutSwitch.text;delay:900
            materialSource:cover.hintSource;light:cover.light;liquid:cover.liquidHints;motion:cover.motion
        }
    }
    TapHandler{acceptedButtons:Qt.RightButton;onTapped:function(ev){cover.contextRequested(ev.position.x,ev.position.y)}}
    NumberAnimation{id:fade;target:cover;property:"blend";from:0;to:1;duration:cover.transitionDuration;easing.type:Easing.InOutCubic}
    Component.onCompleted:load()
}
