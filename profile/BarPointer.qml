pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

// Only accept events with a configured override. A rejected press or wheel
// reaches the original target (including the tray and volume controls).
MouseArea {
    id: pointer
    required property var row
    required property var positions
    required property var bindings
    signal requested(string action, real atX)
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    property string pendingModule: ""
    property string pendingAction: ""
    property string wheelModule: ""
    property real remainder: 0
    readonly property var columns: {
        const map = {}
        for (const key of Object.keys(bindings)) map[positions[key]] = key
        return map
    }
    function keyAt(localX) {
        for (const child of row.visibleChildren) {
            if (localX >= child.x && localX < child.x + child.width)
                return columns[child.Layout.column] || ""
        }
        return ""
    }
    onBindingsChanged: { remainder = 0; pendingAction = "" }
    onPressed: event => {
        pendingModule = keyAt(event.x)
        const button = event.button === Qt.LeftButton ? "left" : event.button === Qt.RightButton ? "right" : "middle"
        pendingAction = bindings[pendingModule]?.[button] || ""
        event.accepted = !!pendingAction
    }
    onClicked: event => {
        if (pendingAction && pendingModule === keyAt(event.x))
            requested(pendingAction,mapToItem(null,event.x,event.y).x)
        pendingAction = ""
    }
    onCanceled: pendingAction = ""
    onWheel: event => {
        const key = keyAt(event.x)
        const delta = event.angleDelta.y ? event.angleDelta.y / 120 : event.pixelDelta.y / 30
        const action = delta && bindings[key]?.[delta > 0 ? "up" : "down"]
        event.accepted = !!action
        if (!action || key !== wheelModule || delta*remainder < 0) remainder = 0
        if (!action) return
        wheelModule = key
        remainder += delta
        const steps = Math.abs(Math.trunc(remainder))
        remainder -= Math.trunc(remainder)
        if (!steps) return
        // A large wheel delta can adjust several volume steps. Toggle a
        // menu only once per event so it cannot immediately close again.
        const count = action === "up" || action === "down" ? Math.min(steps,10) : 1
        for (let i=0;i<count;i++) requested(action,mapToItem(null,event.x,event.y).x)
    }
}
