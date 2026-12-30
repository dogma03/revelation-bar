import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel
    required property var origin
    required property real titleX
    readonly property var player: Sys.media.player
    readonly property real duration: player?.lengthSupported ? Math.max(0, player.length) : 0
    property real elapsed: 0

    property bool requested: Ui.mediaScreen === origin
    readonly property bool presented: card.present
    screen: origin
    visible: presented && !WidgetPrefs.presenting
    mask: requested ? null : emptyInput
    Region { id: emptyInput }
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-media"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    component Label: Text {
        font.family: Theme.mono
        color: Theme.fg
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Action: Rectangle {
        required property string glyph
        property real glyphScale: 1
        property bool marked: false
        signal activated()
        implicitWidth: 44
        implicitHeight: 30
        color: hover.hovered ? Theme.line : Theme.surface
        border.color: marked ? Theme.accent : Theme.line
        Label { anchors.centerIn: parent; text: parent.glyph; scale: parent.glyphScale; color: parent.enabled ? Theme.accent : Theme.dim }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: parent.activated() }
    }

    function refresh() {
        elapsed = player?.positionSupported ? Math.max(0, player.position) : 0
    }
    function timestamp(seconds) {
        const t = Math.floor(seconds)
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0")
    }
    onPlayerChanged: refresh()
    Component.onCompleted: refresh()
    Connections {
        target: panel.player
        function onPositionChanged() { panel.refresh() }
        function onUniqueIdChanged() { panel.refresh() }
    }
    Timer {
        interval: 500
        repeat: true
        running: Sys.media.playing && panel.duration > 0 && !!panel.player?.positionSupported
        onTriggered: panel.refresh()
    }

    PanelShade { progress: card.progress }
    MouseArea { anchors.fill: parent; onClicked: Ui.closeAll() }
    PanelEntrance {
        id: card
        requested: panel.requested
        pivot: 0.5
        effectInk: Theme.accent
        width: Math.min(332, panel.width - 12)
        height: content.implicitHeight + 24
        x: Math.max(6, Math.min(panel.titleX, panel.width - width - 6))
        anchors.top: Theme.barPosition === "top" ? parent.top : undefined
        anchors.bottom: Theme.barPosition === "bottom" ? parent.bottom : undefined
        anchors.margins: Theme.barHeight + 6
        color: Theme.surface
        border.color: Theme.line
        border.width: WidgetPrefs.asciiShell ? 0 : 1
        AsciiFrame { visible: WidgetPrefs.asciiShell }
        radius: Theme.radius
        MouseArea { anchors.fill: parent }

        PanelStack {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            panelKey: "media"
            gap: 5
            Loader {
                Layout.column: 0
                Layout.row: content.slot("art")
                Layout.alignment: Qt.AlignHCenter
                active: content.shown("art") && WidgetPrefs.asciiArtwork && !!panel.player?.trackArtUrl
                visible: content.shown("art") && (active)
                sourceComponent: AsciiCover { url: panel.player?.trackArtUrl || "" }
            }
            Label { Layout.column: 0; Layout.row: content.slot("title"); Layout.fillWidth: true; text: Sys.media.title; font.bold: true }
            Label { Layout.column: 0; Layout.row: content.slot("artist"); Layout.fillWidth: true; visible: content.shown("artist") && text.length > 0; text: Sys.media.artist; color: Theme.muted }
            RowLayout {
                Layout.column: 0
                Layout.row: content.slot("seek")
                visible: content.shown("seek") && (panel.duration > 0 && !!panel.player?.positionSupported)
                Label { text: panel.timestamp(seek.pressed ? seek.preview : panel.elapsed) }
                Item {
                    Layout.fillWidth: true
                    implicitHeight: 24
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        color: Theme.line
                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.min(1, (seek.pressed ? seek.preview : panel.elapsed) / (panel.duration || 1))
                            color: Theme.accent
                        }
                    }
                    MouseArea {
                        id: seek
                        anchors.fill: parent
                        enabled: !!panel.player?.canSeek && panel.duration > 0
                        cursorShape: Qt.PointingHandCursor
                        readonly property real preview: panel.duration * Math.min(1, Math.max(0, mouseX / (width || 1)))
                        property var dragPlayer
                        property var dragTrack
                        onPressed: {
                            dragPlayer = panel.player
                            dragTrack = panel.player.uniqueId
                        }
                        onReleased: {
                            if (panel.player && panel.player === dragPlayer && panel.player.uniqueId === dragTrack && panel.player.canSeek)
                                panel.player.position = preview
                        }
                    }
                }
                Label { text: panel.timestamp(panel.duration) }
            }
            RowLayout {
                Layout.column: 0
                Layout.row: content.slot("controls")
                visible: content.shown("controls")
                Layout.alignment: Qt.AlignHCenter
                Action { glyph: "⏮"; enabled: !!panel.player?.canGoPrevious; onActivated: panel.player.previous() }
                Action { glyph: Sys.media.playing ? "❚❚" : "▶"; glyphScale: Sys.media.playing ? 0.75 : 1; enabled: !!panel.player?.canTogglePlaying; onActivated: panel.player.togglePlaying() }
                Action { glyph: "⏭"; enabled: !!panel.player?.canGoNext; onActivated: panel.player.next() }
                Action {
                    glyph: "CC"
                    visible: !!Modules.captions
                    marked: Modules.captions?.active ?? false
                    Accessible.name: WidgetPrefs.label("Субтитры", "Live captions")
                    onActivated: Modules.captions?.toggle()
                }
            }
        }
    }
}
