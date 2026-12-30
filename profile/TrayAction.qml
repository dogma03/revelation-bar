import QtQuick
import QtQuick.Controls.Basic as C

C.Button {
    id: action
    anchors.left: parent.left
    anchors.right: parent.right
    height: 30
    anchors.margins: 1
    horizontalPadding: 12
    hoverEnabled: true
    background: Rectangle {
        color: action.hovered || action.visualFocus ? Theme.line : Theme.surface
        radius: Theme.radius
    }
    contentItem: Text {
        text: action.text
        color: action.enabled ? Theme.accent : Theme.dim
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
    }
    Keys.onEscapePressed: action.dismissMenu()
    signal dismissMenu()
}
