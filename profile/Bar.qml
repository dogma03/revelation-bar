import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import Quickshell.Wayland as Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// Одна панель = один монитор. Экземпляры создаются в shell.qml
// через Variants по Quickshell.screens.
PanelWindow {
    id: bar

    required property var modelData          // ShellScreen
    screen: modelData
    Component.onCompleted: Ui.barWindows = Ui.barWindows.concat([bar])
    Component.onDestruction: Ui.barWindows = Ui.barWindows.filter(item => item !== bar)
    function usable() {
        if (!visible || width < 1 || height < edgeHeight) return false
        // Auto-hide still keeps the full module row laid out behind the edge.
        return modules.visibleChildren.some(item => item.implicitWidth > 0 && item.width > 0
            && item.x < modules.width && item.x + item.width > 0)
    }

    readonly property var mon: Hyprland.monitorFor(screen)
    readonly property bool onFocusedScreen: mon ? mon.focused : true

    anchors.top: Theme.barPosition === "top"
    anchors.bottom: Theme.barPosition === "bottom"
    anchors.left: true
    anchors.right: true

    // A collapsed layer surface only receives input within its two-pixel edge.
    readonly property int edgeHeight: 2
    implicitHeight: expanded ? Theme.barHeight : edgeHeight
    Behavior on implicitHeight {
        enabled: WidgetPrefs.autoHideBar && !WidgetPrefs.ultraSaving
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }
    exclusiveZone: expanded ? Theme.barHeight : 0
    color: "transparent"

    Wayland.IdleInhibitor {
        window: bar
        enabled: WidgetPrefs.preventIdle || IdlePause.active
    }

    property bool revealed: false
    property var openTrayItem: null
    readonly property bool keepOpen: edgeHover.hovered || !!openTrayItem
        || (Ui.audioOpen && Ui.audioScreen === bar.screen)
        || (!!Ui.mediaScreen && Ui.mediaScreen === bar.screen)
        || (!!Ui.panelOrigin && Ui.panelOrigin === bar.screen)
        || (Ui.wallpaperOpen && Ui.wallpaperOrigin === bar.screen)
        || (revealed && Ui.launcherOpen)
    onKeepOpenChanged: {
        if (keepOpen) {
            dismiss.stop()
            revealed = true
        } else dismiss.restart()
    }
    Timer {
        id: dismiss
        interval: WidgetPrefs.numberOption("barHideDelay", 0, 3000, 180)
        onTriggered: bar.revealed = bar.keepOpen
    }
    readonly property bool expanded: !WidgetPrefs.autoHideBar || revealed
    HoverHandler {
        id: edgeHover
        parent: bar.contentItem
    }

    readonly property string clockFormat: typeof WidgetPrefs.values.barClockFormat === "string"
        ? WidgetPrefs.values.barClockFormat : ""
    SystemClock {
        id: clock
        precision: bar.clockFormat.includes("s") ? SystemClock.Seconds : SystemClock.Minutes
    }

    LazyLoader {
        id: mediaPopup
        readonly property bool wanted: !WidgetPrefs.presenting && Sys.media.active && Ui.mediaScreen === bar.modelData
            && ((modules.shown("media") && !WidgetPrefs.minimalBar)
                || Object.values(WidgetPrefs.barMouse).some(row => Object.values(row).includes("media")))
        property bool retained: false
        active: wanted || retained
        MediaPanel {
            origin: bar.modelData
            titleX: Ui.mediaX
            requested: mediaPopup.wanted
            onPresentedChanged: mediaPopup.retained = presented
        }
    }

    function weekdayKanji(d) {
        return d.toLocaleDateString(WidgetPrefs.locale, "ddd")
    }

    function clockText(d) {
        if (clockFormat) return d.toLocaleString(WidgetPrefs.locale, clockFormat)
        const time = Qt.formatDateTime(d, "hh:mm")
        const date = d.toLocaleDateString(WidgetPrefs.locale, WidgetPrefs.label("dd.MM", "MMM d"))
        return Theme.kanjiWeekday ? weekdayKanji(d) + " " + date + " " + time
                                  : date + " " + time
    }

    // фон-пластина + волосяная линия со стороны рабочего стола
    Rectangle {
        anchors.fill: parent
        anchors.margins: WidgetPrefs.barFrame === "rounded" ? 2 : 0
        radius: WidgetPrefs.barFrame === "rounded" ? height / 2 : 0
        border.width: WidgetPrefs.barFrame === "flat" ? 0 : Theme.edgeWidth
        border.color: Theme.line
        color: /^#[0-9a-f]{6}$/i.test(WidgetPrefs.values.barBackground || "")
            ? WidgetPrefs.values.barBackground : "#000000"
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.edgeWidth
        color: Theme.line
        visible: WidgetPrefs.barFrame === "flat" && Theme.barPosition === "top"
        anchors.bottom: parent.bottom
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.edgeWidth
        color: Theme.line
        visible: WidgetPrefs.barFrame === "flat" && Theme.barPosition === "bottom"
        anchors.top: parent.top
    }

    Loader {
        anchors.fill: parent
        visible: bar.expanded && !WidgetPrefs.sessionLocked
        active: WidgetPrefs.batteryGlitch(Sys.telemetry.bat, Sys.telemetry.batteryState)
        sourceComponent: AsciiBattery { level: Sys.telemetry.bat }
    }

    // маленькая строка-метка:  tag value
    component Stat: RowLayout {
        id: stat
        property string tag: ""
        property string val: ""
        property color valColor: Theme.fg
        signal clicked

        spacing: 4
        Text {
            text: stat.tag
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
        }
        Text {
            text: stat.val
            color: stat.valColor
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
        }

        TapHandler { onTapped: stat.clicked() }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    GridLayout {
        // Retain the full layout height while the window slides over its contents.
        height: Theme.barHeight
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: Theme.barPosition === "top" ? parent.bottom : undefined
        anchors.top: Theme.barPosition === "bottom" ? parent.top : undefined
        anchors.leftMargin: Theme.pad + (WidgetPrefs.barFrame === "rounded" ? 6 : 0)
        anchors.rightMargin: Theme.pad + (WidgetPrefs.barFrame === "rounded" ? 6 : 0)
        id: modules
        columnSpacing: WidgetPrefs.numberOption("barGap", 0, 48,
            WidgetPrefs.barStyle === "compact" ? 3 : WidgetPrefs.barStyle === "spacious" ? 10 : Theme.gap)
        rowSpacing: 0
        function shown(key) {
            if (key === "notifications" && !Modules.notifications) return false
            if (key === "wallpaper" && !(Modules.wallpaper && Modules.has("panels"))) return false
            if (key === "power" && !Modules.has("panels")) return false
            if (WidgetPrefs.presenting && ["title","media","tray","tags","wifi","bluetooth"].includes(key)) return false
            return WidgetPrefs.barSlots[key] < WidgetPrefs.zoneStride * 3
        }
        Item { Layout.row: 0; Layout.column: WidgetPrefs.zoneStride - 1; Layout.fillWidth: true }
        Item { Layout.row: 0; Layout.column: WidgetPrefs.zoneStride * 2 - 1; Layout.fillWidth: true }

        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.privacy
            Layout.alignment: Qt.AlignVCenter
            visible: modules.shown("privacy") && CaptureFeed.active && !!CaptureFeed.badge
            text: "[" + CaptureFeed.badge + "]"
            color: captureHover.hovered ? Theme.fg : Theme.warn
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.bold: true
            TapHandler { onTapped: Ui.toggleCapture(bar.screen) }
            HoverHandler { id: captureHover; cursorShape: Qt.PointingHandCursor }
        }
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.timer
            Layout.alignment: Qt.AlignVCenter
            visible: modules.shown("timer") && QuickTimers.entries.length > 0
            text: (WidgetPrefs.asciiShell ? "T−" : "◷ ") + QuickTimers.remaining
                + (QuickTimers.entries.length > 1 ? " +"+(QuickTimers.entries.length-1) : "")
            color: timerHover.hovered ? Theme.fg : Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            HoverHandler { id: timerHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: QuickTimers.showRequested() }
        }
        // ---- логотип: клик открывает лаунчер --------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.brand
            visible: modules.shown("brand") && !WidgetPrefs.minimalBar && Theme.brand !== ""
            Layout.alignment: Qt.AlignVCenter
            text: WidgetPrefs.barSymbol("brand", Theme.brand)
            color: brandHover.hovered ? Theme.fg : Theme.accent
            font.family: Theme.ui
            font.pixelSize: Theme.fontSize
            font.bold: true
            font.letterSpacing: 2

            TapHandler { onTapped: Modules.has("launcher") ? Ui.toggleLauncher() : Ui.openSettings("bar") }
            HoverHandler { id: brandHover; cursorShape: Qt.PointingHandCursor }
        }

        Rectangle {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.brand + 1
            visible: modules.shown("brand") && !WidgetPrefs.minimalBar && Theme.brand !== ""
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 1
            Layout.preferredHeight: 13
            color: Theme.line
        }

        // ---- воркспейсы ---------------------------------------------
        MangoTagRow {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.tags
            visible: modules.shown("tags") && !WidgetPrefs.minimalBar && MangoTags.enabled
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: 500
            tags: visible ? MangoTags.forOutput(bar.screen?.name || "") : []
        }
        Row {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.tags
            visible: modules.shown("tags") && !WidgetPrefs.minimalBar && !MangoTags.enabled
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Repeater {
                model: parent.visible ? Hyprland.workspaces : null

                delegate: Text {
                    required property var modelData

                    readonly property bool hasWindows: modelData.toplevels.values.length > 0
                    readonly property string label: modelData.id < 0 ? modelData.name
                                                                    : String(modelData.id)

                    text: "[" + label + "]"
                    color: modelData.focused ? Theme.accent
                         : hasWindows ? Theme.fg
                         : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize
                    font.bold: modelData.focused
                    opacity: hasWindows || modelData.focused ? 1.0 : 0.6

                    TapHandler {
                        onTapped: Hyprland.dispatch("workspace " + modelData.name)
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }

        Rectangle {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.tags + 1
            visible: modules.shown("tags") && !WidgetPrefs.minimalBar
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 1
            Layout.preferredHeight: 13
            color: Theme.line
        }

        // ---- заголовок активного окна --------------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.title
            visible: modules.shown("title") && !WidgetPrefs.minimalBar
            Layout.preferredWidth: Math.min(implicitWidth, 240)
            Layout.maximumWidth: 240
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: {
                if (!visible) return ""
                if (!bar.onFocusedScreen)
                    return bar.mon ? bar.mon.name : ""
                const t = Hyprland.activeToplevel ? Hyprland.activeToplevel.title : ""
                return t === "" ? "" : "▸ " + t
            }
            color: bar.onFocusedScreen ? Theme.muted : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
        }

        // ---- сейчас играет (MPRIS) --------------------------------
        Row {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.media
            visible: modules.shown("media") && !WidgetPrefs.minimalBar && Theme.showMedia && Sys.media.active
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: Theme.mediaMaxWidth
            spacing: 6

            Text {
                width: 12
                text: Sys.media.playing ? "❚❚" : "▶"
                color: Theme.accent
                font.family: Theme.mono
                font.pixelSize: Sys.media.playing ? Math.round((Theme.fontSize - 1) * 0.75) : Theme.fontSize - 1
                height: Math.max(implicitHeight, Theme.fontSize + 2)
                verticalAlignment: Text.AlignVCenter
                TapHandler { onTapped: { if (Sys.media.player?.canTogglePlaying) Sys.media.player.togglePlaying() } }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            Text {
                id: trackLabel
                width: Math.min(implicitWidth, Theme.mediaMaxWidth - 22)
                text: {
                    if (!visible) return ""
                    const t = Sys.media.title
                    const a = Sys.media.artist
                    return a !== "" ? a + " — " + t : t
                }
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize
                TapHandler {
                    onTapped: {
                        Ui.closeAll()
                        Ui.mediaX = trackLabel.mapToItem(null, 0, 0).x
                        Ui.mediaScreen = bar.modelData
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            WheelHandler {
                onWheel: wheel => {
                    const player = Sys.media.player
                    if (wheel.angleDelta.y > 0 && player?.canGoPrevious) player.previous()
                    if (wheel.angleDelta.y < 0 && player?.canGoNext) player.next()
                }
            }
        }

        // Регулятор звука принимает прокрутку на всей высоте бара.
        Item {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.volume
            visible: modules.shown("volume") && !WidgetPrefs.minimalBar && Theme.showVolume && Sys.volume.pct >= 0
            Layout.fillHeight: true
            implicitWidth: volumeLabel.implicitWidth + 8
            Row {
                id: volumeLabel
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: Sys.volume.muted ? WidgetPrefs.label("тихо", "mute") : WidgetPrefs.label("звук", "vol")
                    color: Sys.volume.muted ? Theme.warn : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize
                }
                Text {
                    text: Sys.volume.pct + "%"
                    color: Theme.fg
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize
                }
            }
            VolumeInput {
                anchors.fill: parent
                onAction: command => Sys.volume.act([command])
                onOpenMenu: Ui.toggleAudio(bar.screen)
            }
        }

        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.mic
            visible: modules.shown("mic") && WidgetPrefs.showWhen("mic", WidgetFeeds.recording) && Theme.showVolume && Sys.volume.microphone !== null
            text: Sys.volume.microphone ? WidgetPrefs.label("мик выкл", "mic off") : WidgetPrefs.label("мик", "mic")
            color: Sys.volume.microphone ? Theme.warn : Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            TapHandler { onTapped: Sys.volume.act(["mic"]) }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }

        // ---- телеметрия: клик = мини-монитор процессов ----------------
        Stat {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.cpu
            visible: modules.shown("cpu") && !WidgetPrefs.minimalBar && Theme.showCpu
            Layout.alignment: Qt.AlignVCenter
            tag: WidgetPrefs.label("ЦП", "cpu")
            val: visible ? Sys.telemetry.cpu + "%" : ""
            valColor: visible && Sys.telemetry.cpu > 80 ? Theme.warn : Theme.fg
            onClicked: Ui.toggleSys(bar.screen)
        }

        Stat {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.mem
            visible: modules.shown("mem") && !WidgetPrefs.minimalBar && Theme.showMem
            Layout.alignment: Qt.AlignVCenter
            tag: WidgetPrefs.label("ОЗУ", "mem")
            val: visible ? Sys.telemetry.mem + "%" : ""
            valColor: visible && Sys.telemetry.mem > 85 ? Theme.warn : Theme.fg
            onClicked: Ui.toggleSys(bar.screen)
        }

        Stat {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.battery
            visible: modules.shown("battery") && WidgetPrefs.showWhen("battery",
                Sys.telemetry.bat <= 20 && Sys.telemetry.batteryState === "Discharging") && Theme.showBat && Sys.telemetry.bat >= 0
            Layout.alignment: Qt.AlignVCenter
            tag: WidgetPrefs.label("АКБ", "bat")
            val: visible ? Sys.telemetry.bat + "%" + (Sys.telemetry.charging ? "⚡" : "") : ""
            onClicked: Ui.toggleBattery(bar.screen)
            valColor: !visible ? Theme.fg : Sys.telemetry.bat < 15 && !Sys.telemetry.charging ? Theme.alert
                    : Sys.telemetry.bat < 35 && !Sys.telemetry.charging ? Theme.warn
                    : Theme.fg
        }

        MouseBatteryLabel {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.mouseBattery
            Layout.alignment: Qt.AlignVCenter
            readonly property var meter: Sys.telemetry.mouse
            visible: modules.shown("mouseBattery") && meter.watching
            text: meter.label
            color: mouseBatteryHover.hovered ? Theme.fg : meter.level < 0 ? Theme.muted
                   : meter.level <= 15 ? Theme.warn : Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            HoverHandler { id: mouseBatteryHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: parent.meter.read() }
            C.ToolTip.visible: mouseBatteryHover.hovered
            C.ToolTip.delay: 300
            C.ToolTip.text: "VXE R1 SE+  ·  "+meter.message+"\n"+WidgetPrefs.label("Нажми для обновления","Click to refresh")
        }
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.updates
            Layout.alignment: Qt.AlignVCenter
            visible: modules.shown("updates") && WidgetPrefs.showWhen("updates", WidgetFeeds.pendingUpdates > 0)
            text: "↑ " + (WidgetFeeds.pendingUpdates >= 0 ? WidgetFeeds.pendingUpdates : WidgetFeeds.updateError ? "?" : "…")
            color: Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            C.ToolTip.visible: updatesHover.hovered
            C.ToolTip.text: WidgetFeeds.updateError ? WidgetPrefs.label("Не удалось проверить обновления", "Could not check for updates")
                : WidgetPrefs.barNames.updates
            HoverHandler { id: updatesHover }
        }

        // ---- системный трей -------------------------------------------
        Row {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.tray
            visible: modules.shown("tray") && !WidgetPrefs.minimalBar && Theme.showTray && SystemTray.items.values.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 5

            Repeater {
                // Popups have their own surfaces. Drop the delegates as well as hiding the row.
                model: parent.visible ? SystemTray.items : null

                delegate: Item {
                    id: trayItem
                    readonly property bool menuOpen: trayMenu.visible || contextMenu.item?.visible === true
                    onMenuOpenChanged: {
                        if (menuOpen) bar.openTrayItem = trayItem
                        else if (bar.openTrayItem === trayItem) bar.openTrayItem = null
                    }

                    required property var modelData

                    visible: modelData.status !== Status.Passive
                    implicitWidth: 16
                    implicitHeight: 16

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 14
                        source: trayItem.modelData.icon
                    }

                    QsMenuAnchor {
                        id: trayMenu
                        menu: trayItem.modelData.menu
                        anchor.item: trayItem
                        anchor.edges: Theme.barPosition === "top" ? Edges.Bottom : Edges.Top
                        anchor.gravity: anchor.edges
                    }

                    Process {
                        id: closeTrayProcess
                        command: [Quickshell.shellPath("kiroshi-tray-close"), trayItem.modelData.id]
                        stderr: SplitParser { onRead: line => console.warn("Revelation tray:", line) }
                        onExited: code => {
                            if (code !== 0) console.warn("Revelation tray: не удалось закрыть процесс")
                        }
                    }

                    LazyLoader {
                        id: contextMenu
                        PopupWindow {
                            id: trayContext
                            anchor.item: trayItem
                            anchor.edges: Theme.barPosition === "top" ? Edges.Bottom : Edges.Top
                            anchor.gravity: anchor.edges
                            visible: true
                            onVisibleChanged: if (!visible) contextMenu.active = false
                            grabFocus: true
                            readonly property var muteKeys: Modules.notifications?.muteKeys(trayItem.modelData.id, trayItem.modelData.title) ?? []
                            readonly property bool muted: muteKeys.some(k => Modules.notifications.rules.modeFor(k) === "history")
                            implicitWidth: Math.ceil(Math.max(closeProcessItem.implicitWidth, muteItem.implicitWidth)) + 2
                            implicitHeight: 63
                            color: Theme.line

                            TrayAction {
                                id: muteItem
                                onDismissMenu: trayContext.visible = false
                                y: 1
                                focus: true
                                text: trayContext.muted ? WidgetPrefs.label("Включить уведомления", "Enable notifications") : WidgetPrefs.label("Заглушить уведомления", "Mute notifications")
                                enabled: trayContext.muteKeys.length > 0
                                onClicked: {
                                    const mode = trayContext.muted ? "sound" : "history"
                                    for (const key of trayContext.muteKeys) Modules.notifications.rules.setMode(key, mode)
                                    trayContext.visible = false
                                }
                            }
                            TrayAction {
                                id: closeProcessItem
                                onDismissMenu: trayContext.visible = false
                                y: 32
                                text: closeTrayProcess.running ? WidgetPrefs.label("Закрывается…", "Closing…") : WidgetPrefs.label("Закрыть процесс", "Close process")
                                enabled: !closeTrayProcess.running
                                onClicked: {
                                    closeTrayProcess.running = true
                                    trayContext.visible = false
                                }
                            }
                        }
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        onTapped: (eventPoint, button) => {
                            const item = trayItem.modelData
                            if (button === Qt.MiddleButton) {
                                item.secondaryActivate()
                            } else if (button === Qt.RightButton || item.onlyMenu) {
                                if (button === Qt.RightButton)
                                    contextMenu.active = true
                                else if (item.hasMenu)
                                    trayMenu.open()
                            } else {
                                item.activate()
                            }
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }

        // ---- раскладка: клик = следующая ------------------------------
        Row {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.layout
            visible: modules.shown("layout") && Theme.showLayout && KbLayout.layouts.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Repeater {
                model: parent.visible ? KbLayout.layouts : []

                delegate: Text {
                    required property var modelData
                    required property int index

                    text: modelData.toUpperCase()
                    color: index === KbLayout.index ? Theme.accent
                         : layoutHover.hovered ? Theme.muted
                         : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                    font.bold: index === KbLayout.index
                }
            }

            Text {
                visible: parent.visible && KbLayout.caps
                text: "⇪"
                color: Theme.warn
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: KbLayout.next() }
            HoverHandler { id: layoutHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- wi-fi: клик = панель сетей -------------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.wifi
            visible: modules.shown("wifi") && !WidgetPrefs.minimalBar && Theme.showWifi
            Layout.alignment: Qt.AlignVCenter
            text: WidgetPrefs.barSymbol("wifi", "\uf1eb")
            color: !visible ? Theme.dim : wifiHover.hovered ? Theme.fg
                 : !Net.available ? Theme.dim
                 : !Net.enabled ? Theme.dim
                 : Net.connected ? (Net.signalPct < 30 ? Theme.warn : Theme.accent)
                 : Theme.muted
            font.family: WidgetPrefs.defaultFont
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.toggleWifi(bar.screen) }
            HoverHandler { id: wifiHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- bluetooth: клик = панель устройств -----------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.bluetooth
            visible: modules.shown("bluetooth") && !WidgetPrefs.minimalBar && Theme.showBluetooth
            Layout.alignment: Qt.AlignVCenter
            text: WidgetPrefs.barSymbol("bluetooth", "\uf293")
            color: !visible ? Theme.dim : btHover.hovered ? Theme.fg
                 : !Bt.available ? Theme.dim
                 : !Bt.enabled ? Theme.dim
                 : Bt.connectedCount > 0 ? Theme.accent
                 : Theme.muted
            font.family: WidgetPrefs.defaultFont
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.toggleBt(bar.screen) }
            HoverHandler { id: btHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- уведомления: клик = история ------------------------------
        Row {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.notifications
            visible: modules.shown("notifications") && Theme.showNotifications
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: WidgetPrefs.presenting ? "[◉]" : WidgetPrefs.barSymbol("notifications", "\uf0f3")
                color: WidgetPrefs.presenting ? Theme.accent : (Modules.notifications?.unread ?? 0) > 0 ? Theme.warn
                     : notifHover.hovered ? Theme.fg
                     : Theme.dim
                font.family: WidgetPrefs.defaultFont
                font.pixelSize: Theme.fontSize

                TapHandler { onTapped: Ui.toggleNotify(bar.screen) }
                HoverHandler { id: notifHover; cursorShape: Qt.PointingHandCursor }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !WidgetPrefs.presenting && (Modules.notifications?.unread ?? 0) > 0
                text: (Modules.notifications?.unread ?? 0)
                color: Theme.warn
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }
        }

        Rectangle {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.clock - 1
            visible: modules.shown("clock") && !WidgetPrefs.minimalBar
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 1
            Layout.preferredHeight: 13
            color: Theme.line
        }

        // ---- часы: клик = календарь ----------------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.clock
            visible: modules.shown("clock")
            Layout.alignment: Qt.AlignVCenter
            text: bar.clockText(clock.date)
            color: clockHover.hovered ? Theme.accent : Theme.fg
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: Theme.letterSpacing

            TapHandler { onTapped: Ui.toggleCalendar(bar.screen) }
            HoverHandler { id: clockHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- обои -----------------------------------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.wallpaper
            visible: modules.shown("wallpaper") && !WidgetPrefs.minimalBar && Theme.showWallpaper
            Layout.alignment: Qt.AlignVCenter
            text: WidgetPrefs.barSymbol("wallpaper", "▦")
            color: wallpaperHover.hovered ? Theme.accent : Theme.dim
            font.family: WidgetPrefs.defaultFont
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.toggleWallpaper(bar.screen) }
            HoverHandler { id: wallpaperHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- питание --------------------------------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.power
            visible: modules.shown("power") && Theme.showPower
            Layout.alignment: Qt.AlignVCenter
            text: WidgetPrefs.barSymbol("power", "⏻")
            color: powerHover.hovered ? Theme.alert : Theme.dim
            font.family: WidgetPrefs.defaultFont
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.togglePower(bar.screen) }
            HoverHandler { id: powerHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- мигающий терминальный курсор ----------------------------
        Text {
            Layout.row: 0
            Layout.column: WidgetPrefs.barSlots.cursor
            id: cursor
            property bool lit: true
            visible: modules.shown("cursor") && !WidgetPrefs.minimalBar
            // Blinking should not reflow the other modules twice per cycle.
            opacity: lit ? 1 : 0
            Layout.alignment: Qt.AlignVCenter
            text: "█"
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1

            Timer {
                interval: 620
                running: bar.expanded && cursor.visible && !WidgetPrefs.sessionLocked
                onRunningChanged: cursor.lit = true
                repeat: true
                onTriggered: cursor.lit = !cursor.lit
            }
        }
    }

    Loader {
        id: pointerLayer
        x: modules.x
        y: modules.y
        width: modules.width
        height: modules.height
        active: bar.expanded && !WidgetPrefs.sessionLocked && Object.keys(WidgetPrefs.barMouse).length > 0
        sourceComponent: BarPointer {
            row: modules
            positions: WidgetPrefs.barSlots
            bindings: WidgetPrefs.barMouse
            onRequested: (action, atX) => {
                const player = Sys.media.player
                switch (action) {
                case "off": break
                case "launcher": Ui.toggleLauncher(); break
                case "calendar": Ui.toggleCalendar(bar.screen); break
                case "notifications": Ui.toggleNotify(bar.screen); break
                case "dnd": Ui.toggleDnd(); break
                case "audio": Ui.toggleAudio(bar.screen); break
                case "up": case "down": case "mute": case "mic": Sys.volume.act([action]); break
                case "play": if (player?.canTogglePlaying) player.togglePlaying(); break
                case "previous": if (player?.canGoPrevious) player.previous(); break
                case "next": if (player?.canGoNext) player.next(); break
                case "media":
                    if (WidgetPrefs.presenting || !Sys.media.active) break
                    const openPlayer = Ui.mediaScreen !== bar.modelData
                    Ui.closeAll()
                    if (openPlayer) { Ui.mediaX = atX; Ui.mediaScreen = bar.modelData }
                    break
                case "wifi": Ui.toggleWifi(bar.screen); break
                case "bluetooth": Ui.toggleBt(bar.screen); break
                case "layout": KbLayout.next(); break
                case "system": Ui.toggleSys(bar.screen); break
                case "battery": Ui.toggleBattery(bar.screen); break
                case "capture": if (!WidgetPrefs.presenting) Ui.toggleCapture(bar.screen); break
                case "timer": QuickTimers.showRequested(); break
                case "power": Ui.togglePower(bar.screen); break
                case "wallpaper": Ui.toggleWallpaper(bar.screen); break
                case "random": Modules.wallpaper?.random(); break
                case "minimal": WidgetPrefs.save("minimalBar",!WidgetPrefs.minimalBar); break
                case "control": Ui.openSettings(); break
                }
            }
        }
    }
}
