import QtQuick
import ".."

// Segments side by side, one active: picks between views of the same list.
Rectangle {
    id: root

    property var options: []
    property string current: ""

    signal picked(string option)

    width: segments.width + 2
    color: Config.clear
    border.color: Config.border
    border.width: 1

    Row {
        id: segments

        x: 1
        y: 1
        height: parent.height - 2

        Repeater {
            model: root.options

            Rectangle {
                id: segment

                required property string modelData
                readonly property bool active: modelData === root.current

                width: label.width + 2 * Config.buttonPadX
                height: parent.height
                color: active ? Config.activeFill : hover.containsMouse ? Config.hoverFill : Config.clear

                Label {
                    id: label

                    anchors.centerIn: parent
                    text: segment.modelData
                    color: segment.active ? Config.fgInvert : Config.fg
                }

                MouseArea {
                    id: hover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(segment.modelData)
                }
            }
        }
    }
}
