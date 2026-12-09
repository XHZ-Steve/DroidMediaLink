pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Control {
    id: scroller
    required property var tokens
    default property alias scrollContent: viewport.flickableData
    property alias contentHeight: viewport.contentHeight
    Accessible.role: Accessible.Pane
    focusPolicy: Qt.TabFocus
    Keys.onUpPressed: verticalBar.decrease()
    Keys.onDownPressed: verticalBar.increase()

    contentItem: Flickable {
        id: viewport
        acceptedButtons: Qt.LeftButton
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        clip: true
        ScrollBar.vertical: ScrollBar {
            id: verticalBar
            policy: ScrollBar.AsNeeded
            contentItem: Rectangle {
                implicitWidth: 5
                radius: 3
                color: scroller.tokens.secondaryText
                opacity: 0.45
            }
        }
    }
}
