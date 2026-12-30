pragma ComponentBehavior: Bound
import QtQuick

// Narrow bursts behind the bar contents. Never disturb application windows.
Item {
    id: damage
    required property int level
    property int sequence: 0
    property int step: 0
    property real lastBurst: 0
    clip: true
    readonly property color ink: WidgetPrefs.asciiColor || (level <= 10 ? Theme.alert : Theme.warn)
    Timer {
        interval: damage.level <= 10 ? 16000 : damage.level <= 15 ? 27000 : 42000
        running: damage.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const now = Date.now()
            if (now - damage.lastBurst < interval - 100) return
            damage.lastBurst = now
            ++damage.sequence
            damage.step = 0
            burst.restart()
        }
    }
    Timer {
        id: burst
        repeat: true
        interval: Math.round(72/WidgetPrefs.asciiSpeed)
        onTriggered: if (++damage.step >= 4) stop()
    }
    Repeater {
        model: burst.running ? (damage.level <= 10 ? 4 : 2) : 0
        Text {
            required property int index
            x: (damage.width - width) * ((damage.sequence*0.382 + index*0.27) % 1) + 5*(damage.step%3)
            y: index%2 ? damage.height-height+2 : -2
            opacity: (4-damage.step)*0.11
            font.family: WidgetPrefs.asciiFont
            font.pixelSize: 10
            color: damage.ink
            textFormat: Text.PlainText
            text: {
                const ramp = WidgetPrefs.asciiSymbols
                let s = ""
                for (let i = 0; i < 20*WidgetPrefs.asciiDensity; ++i)
                    s += ramp[(index + i*i + damage.step*3) % ramp.length]
                return s
            }
        }
    }
}
