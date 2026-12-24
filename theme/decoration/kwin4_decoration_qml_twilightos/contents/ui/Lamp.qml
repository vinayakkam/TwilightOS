import QtQuick
import org.kde.kwin.decoration

// One round window button. The colour goes out when the window is in the background, and the
// sign appears while the pointer is over the button.
DecorationButton {
    id: lamp
    property color light
    property color off
    property bool lit: decoration.client.active || hovered
    width: 24
    height: 28

    Rectangle {
        id: disc
        anchors.centerIn: parent
        width: 14
        height: 14
        radius: 7
        antialiasing: true
        color: !lamp.enabled || !lamp.lit ? lamp.off : lamp.pressed ? Qt.darker(lamp.light, 1.25) : lamp.light
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.16)
        Behavior on color { ColorAnimation { duration: 120 } }

        Item {
            anchors.fill: parent
            visible: lamp.hovered && lamp.enabled
            readonly property color ink: Qt.rgba(0, 0, 0, 0.62)
            id: sign
            Rectangle {     // close and maximise: two strokes; minimise: one
                anchors.centerIn: parent
                width: 8; height: 1.6; radius: 0.8; antialiasing: true; color: sign.ink
                rotation: lamp.buttonType === DecorationOptions.DecorationButtonClose ? 45 : 0
            }
            Rectangle {
                anchors.centerIn: parent
                visible: lamp.buttonType === DecorationOptions.DecorationButtonClose
                      || (lamp.buttonType === DecorationOptions.DecorationButtonMaximizeRestore && !decoration.client.maximized)
                width: 8; height: 1.6; radius: 0.8; antialiasing: true; color: sign.ink
                rotation: lamp.buttonType === DecorationOptions.DecorationButtonClose ? -45 : 90
            }
        }
    }
}
