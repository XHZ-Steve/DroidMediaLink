pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import "../components"

Item {
    id: dialogs
    required property var controller
    required property var tokens
    required property Item overlayRoot
    property Item materialSource: null
    property var popupMaterial: ({})
    property string iconFontFamily: ""
    property bool light: false
    property bool liquid: true
    property bool highContrast: false
    property bool motion: true
    property real interfaceMotionRate: 1
    property real glassMotionRate: 1
    property color foreground: tokens.text
    property color muted: tokens.secondaryText
    property color accent: tokens.accent
    property string selectedDeviceUrl: ""

    readonly property bool coverDialogVisible: coverDialog.visible
    readonly property bool matchDialogVisible: matchDialog.visible
    readonly property bool coverSaveVisible: coverSave.visible

    function openDiscovery() {
        discovery.open()
        controller.discover()
    }

    function openMatchLyrics() {
        query.text = controller.titleForSearch() + " " + controller.artist
        matchDialog.open()
    }

    function openCoverSearch() {
        coverTitle.text = controller.title
        coverArtist.text = controller.artist
        coverAlbum.text = controller.album
        coverDialog.searched = false
        coverDialog.open()
    }

    function openLyricFile() {
        lyricFile.open()
    }

    function openCoverSave() {
        const folder = StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        const name = controller.artworkSuggestedName()
        const suffix = controller.artworkSuffix()
        coverSave.currentFolder = folder
        coverSave.selectedFile = folder + "/" + name + "." + suffix
        coverSave.open()
    }

    function openRevoke(url) {
        selectedDeviceUrl = url
        revoke.open()
    }

    function openUpdateAvailable(version) {
        updateConfirm.releaseVersion = version
        updateConfirm.open()
    }

    function syncUpdateBusy(busy) {
        if (busy && dialogs.controller && dialogs.controller.updateProgress >= 0) updateDownload.open()
        else updateDownload.close()
    }

    function showFeedback(message) {
        feedbackText.text = message
        feedback.open()
        feedbackTimer.restart()
    }

    component AppDialog: GlassDialog {
        materialSource: dialogs.materialSource
        configuration: dialogs.popupMaterial
        light: dialogs.light
        motion: dialogs.motion
        motionRate: dialogs.interfaceMotionRate
        glassMotionRate: dialogs.glassMotionRate
        glassEnabled: dialogs.liquid
        highContrast: dialogs.highContrast
        foreground: dialogs.foreground
        surface: dialogs.tokens.elevated
        accent: dialogs.accent
    }

    AppDialog {
        id: updateConfirm
        title: qsTranslate("Main", "Update available")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(440, dialogs.overlayRoot.width - 32)
        property string releaseVersion: ""
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label {
            text: qsTranslate("Main", "Download and install %1? The application will close during installation.").arg(updateConfirm.releaseVersion)
            color: dialogs.foreground
            wrapMode: Text.Wrap
        }
        onAccepted: dialogs.controller.installUpdate()
    }

    AppDialog {
        id: updateDownload
        title: dialogs.controller.updateProgress < 0
             ? qsTranslate("Main", "Checking for updates")
             : qsTranslate("Main", "Downloading update")
        anchors.centerIn: Overlay.overlay
        width: Math.min(400, dialogs.overlayRoot.width - 32)
        standardButtons: Dialog.Cancel
        closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            spacing: 12
            BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 32
                implicitHeight: 32
                running: updateDownload.visible && dialogs.controller.updateProgress < 0
                visible: dialogs.controller.updateProgress < 0
            }
            ProgressBar {
                Layout.fillWidth: true
                visible: dialogs.controller.updateProgress >= 0
                from: 0; to: 1
                value: Math.max(0, dialogs.controller.updateProgress)
            }
        }
        onRejected: dialogs.controller.cancelUpdate()
    }

    AppDialog {
        id: discovery
        objectName: "discovery"
        title: qsTranslate("Main", "Search devices")
        anchors.centerIn: Overlay.overlay
        width: Math.min(440, dialogs.overlayRoot.width - 48)
        height: Math.min(dialogs.overlayRoot.height - 64, implicitHeight)
        modal: true
        standardButtons: Dialog.Close

        ColumnLayout {
            anchors.fill: parent
            ListView {
                id: discoveryList
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: Math.max(56, Math.min(3, dialogs.controller.devices.length) * 64)
                Layout.minimumHeight: 56
                clip: true
                model: dialogs.controller.devices
                spacing: 8
                delegate: ItemDelegate {
                    id: discoveryRow
                    required property var modelData
                    width: ListView.view.width
                    height: 56
                    text: modelData.name || qsTranslate("Main", "Android device")
                    Accessible.name: text
                    contentItem: Label {
                        text: discoveryRow.text
                        textFormat: Text.PlainText
                        color: dialogs.foreground
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 12
                    }
                    background: Rectangle {
                        radius: dialogs.tokens.radius
                        color: discoveryRow.hovered ? dialogs.tokens.hover : dialogs.tokens.selected
                    }
                    onClicked: {
                        discovery.close()
                        dialogs.controller.connectDevice(modelData.url)
                    }
                }
                Label {
                    parent: discoveryList
                    anchors.centerIn: parent
                    visible: !dialogs.controller.devices.length
                    text: qsTranslate("Main", "No devices")
                    color: dialogs.muted
                }
            }
            ActionButton {
                tokens: dialogs.tokens
                iconFontFamily: dialogs.iconFontFamily
                foreground: dialogs.foreground
                accent: dialogs.accent
                light: dialogs.light
                liquid: dialogs.liquid
                motion: dialogs.motion
                motionRate: dialogs.interfaceMotionRate
                hintSource: dialogs.materialSource
                text: qsTranslate("Main", "Search again")
                Layout.alignment: Qt.AlignHCenter
                onClicked: dialogs.controller.discover()
            }
        }
    }

    AppDialog {
        id: pairingDialog
        title: qsTranslate("Main", "Confirm connection")
        anchors.centerIn: Overlay.overlay
        width: Math.min(440, dialogs.overlayRoot.width - 48)
        modal: true
        visible: dialogs.controller.pairingPending
        standardButtons: Dialog.Cancel
        closePolicy: Popup.CloseOnEscape
        onRejected: dialogs.controller.cancelPairing()
        contentItem: ColumnLayout {
            spacing: 20
            Label {
                text: dialogs.controller.pairingCode || qsTranslate("Main", "Connecting")
                color: dialogs.foreground
                font.pixelSize: dialogs.controller.pairingCode ? 42 : 20
                font.family: dialogs.controller.pairingCode ? "Consolas" : dialogs.tokens.family
                font.letterSpacing: dialogs.controller.pairingCode ? 8 : 0
                Layout.alignment: Qt.AlignHCenter
                Accessible.name: qsTranslate("Main", "Confirmation code") + " " + text
            }
            Label {
                text: qsTranslate("Main", "Compare the numbers, then confirm on your phone.")
                color: dialogs.muted
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }

    AppDialog {
        id: matchDialog
        title: qsTranslate("Main", "Match lyrics")
        width: Math.min(dialogs.overlayRoot.width - 60, 620)
        height: 480
        anchors.centerIn: Overlay.overlay
        modal: true
        standardButtons: Dialog.Close

        ColumnLayout {
            anchors.fill: parent
            RowLayout {
                GlassField {
                    id: query
                    tokens: dialogs.tokens
                    foreground: dialogs.foreground
                    accent: dialogs.accent
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Main", "Title and artist")
                    Accessible.name: placeholderText
                    onAccepted: dialogs.controller.searchLyrics(text)
                }
                ActionButton {
                    tokens: dialogs.tokens
                    iconFontFamily: dialogs.iconFontFamily
                    foreground: dialogs.foreground
                    accent: dialogs.accent
                    light: dialogs.light
                    liquid: dialogs.liquid
                    motion: dialogs.motion
                    motionRate: dialogs.interfaceMotionRate
                    hintSource: dialogs.materialSource
                    text: qsTranslate("Main", "Search")
                    onClicked: dialogs.controller.searchLyrics(query.text)
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: dialogs.controller.lyricResults
                delegate: ItemDelegate {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.title + " — " + modelData.artist + "  ·  " + modelData.provider
                    onClicked: {
                        dialogs.controller.bindLyricCandidate(modelData.provider, modelData.sourceId)
                        matchDialog.close()
                    }
                }
            }
        }
    }

    AppDialog {
        id: coverDialog
        objectName: "manualCoverSearch"
        title: qsTranslate("Main", "Search for cover art")
        width: Math.min(dialogs.overlayRoot.width - 48, 540)
        height: Math.min(dialogs.overlayRoot.height - 48, 480)
        anchors.centerIn: Overlay.overlay
        standardButtons: Dialog.Close
        property bool searched: false
        readonly property bool canSearch: dialogs.controller.title.length > 0 && coverTitle.text.trim().length > 0 && coverArtist.text.trim().length > 0

        function search() {
            if (!canSearch) return
            searched = true
            dialogs.controller.searchCovers(coverTitle.text, coverArtist.text, coverAlbum.text)
        }

        onClosed: dialogs.controller.cancelCoverSearch()

        contentItem: ColumnLayout {
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                GlassField {
                    id: coverTitle
                    tokens: dialogs.tokens; foreground: dialogs.foreground; accent: dialogs.accent
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Main", "Track title")
                    Accessible.name: placeholderText
                    onAccepted: coverDialog.search()
                }
                GlassField {
                    id: coverArtist
                    tokens: dialogs.tokens; foreground: dialogs.foreground; accent: dialogs.accent
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Main", "Artist")
                    Accessible.name: placeholderText
                    onAccepted: coverDialog.search()
                }
            }
            RowLayout {
                Layout.fillWidth: true
                GlassField {
                    id: coverAlbum
                    tokens: dialogs.tokens; foreground: dialogs.foreground; accent: dialogs.accent
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Main", "Album (optional)")
                    Accessible.name: placeholderText
                    onAccepted: coverDialog.search()
                }
                ActionButton {
                    tokens: dialogs.tokens
                    iconFontFamily: dialogs.iconFontFamily
                    foreground: dialogs.foreground
                    accent: dialogs.accent
                    light: dialogs.light
                    liquid: dialogs.liquid
                    motion: dialogs.motion
                    motionRate: dialogs.interfaceMotionRate
                    hintSource: dialogs.materialSource
                    text: qsTranslate("Main", "Search")
                    primary: true
                    enabled: coverDialog.canSearch
                    onClicked: coverDialog.search()
                }
            }
            Label {
                visible: dialogs.controller.coverSearchBusy || (coverDialog.searched && !dialogs.controller.coverSearchResults.length)
                text: dialogs.controller.coverSearchBusy ? qsTranslate("Main", "Searching…") : qsTranslate("Main", "No matching covers")
                color: dialogs.muted
            }
            ListView {
                id: coverResultList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: dialogs.controller.coverSearchResults
                delegate: ItemDelegate {
                    id: coverResult
                    required property var modelData
                    required property int index
                    readonly property string sourceName: dialogs.controller.coverProviders.find(row => row.id === modelData.source)?.name ?? modelData.source
                    width: coverResultList.width
                    height: 66
                    Accessible.name: sourceName
                    onClicked: if (dialogs.controller.selectCoverResult(index)) coverDialog.close()
                    background: Rectangle {
                        radius: dialogs.tokens.radius
                        color: coverResult.down ? dialogs.tokens.pressed : coverResult.hovered ? dialogs.tokens.hover : "transparent"
                        border.width: coverResult.visualFocus ? 1 : 0
                        border.color: dialogs.accent
                    }
                    contentItem: RowLayout {
                        spacing: 12
                        Image {
                            Layout.preferredWidth: 50; Layout.preferredHeight: 50
                            source: coverResult.modelData.image
                            sourceSize: Qt.size(96, 96)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        Label {
                            Layout.fillWidth: true
                            text: coverResult.sourceName
                            color: dialogs.foreground
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Label {
                            text: coverResult.modelData.width + " × " + coverResult.modelData.height
                            color: dialogs.muted
                        }
                    }
                }
            }
        }
    }

    FileDialog {
        id: lyricFile
        nameFilters: [qsTranslate("Main", "Lyrics") + " (*.lrc *.yrc *.qrc *.krc *.ttml *.txt)"]
        onAccepted: dialogs.controller.importLyrics(selectedFile)
    }

    FileDialog {
        id: coverSave
        fileMode: FileDialog.SaveFile
        defaultSuffix: dialogs.controller.artworkSuffix()
        nameFilters: [
            qsTranslate("Main", "Images") + " (*." + dialogs.controller.artworkSuffix() + ")",
            "PNG (*.png)",
            "JPEG (*.jpg *.jpeg)"
        ]
        onAccepted: dialogs.controller.saveArtwork(selectedFile)
    }

    AppDialog {
        id: revoke
        title: qsTranslate("Main", "Forget device?")
        anchors.centerIn: Overlay.overlay
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        Label {
            text: qsTranslate("Main", "Saved credentials will be removed. Pair again to reconnect.")
            wrapMode: Text.Wrap
            width: 300
        }
        onAccepted: dialogs.controller.forgetDevice(dialogs.selectedDeviceUrl)
    }

    Popup {
        id: feedback
        background: Rectangle {
            radius: 14
            color: dialogs.tokens.elevated
            border.color: dialogs.tokens.border
            border.width: 1
        }
        padding: 18
        anchors.centerIn: Overlay.overlay
        width: Math.min(500, dialogs.overlayRoot.width - 60)
        modal: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        contentItem: Label {
            id: feedbackText
            wrapMode: Text.Wrap
            color: dialogs.foreground
        }
        Timer {
            id: feedbackTimer
            interval: 6500
            onTriggered: feedback.close()
        }
    }
}
