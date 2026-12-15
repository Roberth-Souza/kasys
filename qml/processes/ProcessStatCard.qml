import QtQuick
import ".."

// A top card: big value with a dim line under it, the last minute beside them.
Card {
    id: root

    property string value: Format.missing
    property string detail: ""
    property var history: []
    // 0..maxValue across the graph; counts pass a round top of their own.
    property real maxValue: 100

    Item {
        anchors.fill: parent

        Column {
            id: reading

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Config.procStatValueWidth

            Label {
                width: parent.width
                text: root.value
                color: root.value === Format.missing ? Config.fgDim : Config.fgActive
                font.pixelSize: Config.fontSizeLarge
            }

            Label {
                visible: root.detail !== ""
                width: parent.width
                text: root.detail
                color: Config.fgDim
                font.pixelSize: Config.fontSizeSmall
            }
        }

        Graph {
            anchors.left: reading.right
            anchors.leftMargin: Config.gap
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height - Config.procSpanHeight
            showAxis: false
            values: root.history
            maxValue: root.maxValue
        }

        // The real span: a graph that started at the opening says so.
        Label {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: root.history.length + "s"
            color: Config.fgDim
            font.pixelSize: Config.fontSizeSmall
        }
    }
}
