import QtQuick
import ".."

// A bordered button: glyph (optional) and text. `strong` fills it, for the
// one action a dialog is about.
Rectangle {
    id: root

    property string text: ""
    property string glyph: ""
    property bool strong: false

    signal clicked()

    implicitWidth: content.width + 2 * Config.buttonPadX
    implicitHeight: Config.buttonHeight
    width: implicitWidth
    height: implicitHeight
    color: root.strong && root.enabled ? Config.activeFill
                                      : hover.containsMouse && root.enabled ? Config.hoverFill : Config.clear
    border.color: Config.border
    border.width: 1

    Row {
        id: content

        anchors.centerIn: parent
        spacing: Config.gap

        Label {
            visible: root.glyph !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            color: label.color
            font.pixelSize: Config.glyphSize
        }

        Label {
            id: label

            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: !root.enabled ? Config.fgDim : root.strong ? Config.fgInvert : Config.fgActive
        }
    }

    MouseArea {
        id: hover

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
