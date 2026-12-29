import QtQuick
import "Motion.js" as Motion

QtObject {
    property bool light: false
    property string glassTone: "auto"
    readonly property bool glassLight: glassTone === "light" ? true : glassTone === "dark" ? false : light
    readonly property bool toneOverridden: glassLight !== light
    readonly property color controlSurface: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0.11, 0.13, 0.20, 0.36))
        : surface
    readonly property color controlFieldFill: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0.11, 0.13, 0.20, 0.16))
        : Qt.rgba(elevated.r, elevated.g, elevated.b, light ? 0.54 : 0.40)
    readonly property color controlFrostedFill: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0.11, 0.13, 0.20, 0.16))
        : Qt.rgba(elevated.r, elevated.g, elevated.b, light ? 0.45 : 0.24)
    readonly property color controlSolidFieldFill: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(0.11, 0.13, 0.20, 0.20))
        : surface
    readonly property color controlBorder: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.38) : Qt.rgba(0.10, 0.12, 0.18, 0.26))
        : border
    readonly property color controlHover: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(0.11, 0.13, 0.20, 0.22))
        : hover
    readonly property color controlPressed: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.40) : Qt.rgba(0.11, 0.13, 0.20, 0.30))
        : pressed
    readonly property color controlSelected: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(0.11, 0.13, 0.20, 0.28))
        : selected
    readonly property color controlThumb: toneOverridden
        ? (glassLight ? "#ffffff" : "#eef1f8")
        : secondaryText
    readonly property color controlPlaceholder: toneOverridden
        ? (glassLight ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(0.12, 0.14, 0.20, 0.65))
        : faintText
    property bool motion: true
    property real motionRate:1
    property color accent: "#bac9ed"
    readonly property string family: "Microsoft YaHei UI"
    readonly property string displayFamily: "Segoe UI Variable Display"
    readonly property string cjkFallback: "Microsoft YaHei UI"
    readonly property int regularWeight: 400
    readonly property int mediumWeight: 500
    readonly property int displayWeight: 600
    readonly property real textLineHeight: 1.25
    readonly property int staticTextRendering: Text.NativeRendering
    readonly property int animatedTextRendering: Text.CurveRendering
    readonly property int caption: 12
    readonly property int body: 14
    readonly property int heading: 24
    readonly property int control: 40
    readonly property int radius: 10
    readonly property int dialogRadius:24
    readonly property int dockRadius:28
    readonly property int floatingRadius:20
    readonly property int trayRadius:22
    readonly property int display:42
    readonly property int artist:18
    readonly property int gap: 8
    readonly property int fast: motion ? Motion.duration(140,motionRate) : 0
    readonly property int progressMotion:motion?Motion.duration(220,motionRate):0
    readonly property color text: light ? "#202431" : "#f5f5fa"
    readonly property color secondaryText: light ? "#555c70" : "#bfc2d1"
    readonly property color faintText: light ? "#626a7c" : "#9299ad"
    readonly property color base: light ? "#f5f6fa" : "#10121b"
    readonly property color surface: light ? "#edf0f7" : "#222633"
    readonly property color elevated: light ? "#fbfcff" : "#202432"
    readonly property color border: light ? "#213b4668" : "#24c5cbe4"
    readonly property color hover: light ? "#0d24305b" : "#13e0e5ff"
    readonly property color pressed: light ? "#2024305b" : "#25e0e5ff"
    readonly property color selected: Qt.rgba(accent.r,accent.g,accent.b,light?.22:.17)
    readonly property color success: light ? "#357864" : "#8ed3b2"
    readonly property color danger: light ? "#ad3c49" : "#f5a1ae"
    readonly property color accentText: "#17202d"
}

