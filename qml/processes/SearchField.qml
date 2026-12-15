import QtQuick
import ".."

// One line of text input with a search glyph and a placeholder.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholder: ""

    color: Config.clear
    border.color: input.activeFocus ? Config.fg : Config.border
    border.width: 1

    Label {
        id: glyph

        anchors.left: parent.left
        anchors.leftMargin: Config.gap
        anchors.verticalCenter: parent.verticalCenter
        width: Config.iconWidth
        horizontalAlignment: Text.AlignHCenter
        text: Config.glyphSearch
        color: Config.fgDim
        font.pixelSize: Config.glyphSize
    }

    TextInput {
        id: input

        anchors.left: glyph.right
        anchors.leftMargin: Config.gap
        anchors.right: parent.right
        anchors.rightMargin: Config.gap
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        selectByMouse: true
        color: Config.fgActive
        selectionColor: Config.activeFill
        selectedTextColor: Config.fgInvert
        font.family: Config.font
        font.pixelSize: Config.fontSize
    }

    Label {
        anchors.fill: input
        verticalAlignment: Text.AlignVCenter
        visible: input.text === ""
        text: root.placeholder
        color: Config.fgDim
    }
}
