import QtQuick
import ".."

// Name | PID | CPU % | Memory, sorted and filtered by the page. A click on a
// heading sorts by it, a click on a row picks it. An app row (isApp) says how
// many processes it sums up; opened, they follow it, indented (child). Scrolls
// by whole rows: the rows are rebuilt every tick, so the hover and the scroll
// position live here, not in them.
Card {
    id: root

    property var rows: []
    // Rows still loading: the first tick after an opening.
    property bool loading: false
    property int selectedPid: -1
    // Set when an app is picked: its row is highlighted, not its main process.
    property string selectedApp: ""
    property string sortKey: ""
    property bool sortDescending: true

    property int firstRow: 0
    property int hoveredIndex: -1
    property real wheelRest: 0

    readonly property int visibleRows: Math.max(0, Math.floor(rowArea.height / Config.procRowHeight))
    readonly property int lastFirstRow: Math.max(0, root.rows.length - root.visibleRows)
    readonly property var shownRows: root.rows.slice(root.firstRow, root.firstRow + root.visibleRows)

    signal picked(var row)
    signal sortRequested(string key)

    function scrollTo(row) { root.firstRow = Math.max(0, Math.min(root.lastFirstRow, row)); }

    onLastFirstRowChanged: root.scrollTo(root.firstRow)

    // One line: the name takes what the number columns leave.
    component Cells: Item {
        id: cells

        property string name: ""
        property string pid: ""
        property string cpu: ""
        property string mem: ""
        property string note: ""
        property string icon: ""
        property string chevron: ""
        property int indent: 0
        property color textColor: Config.fg
        property color nameColor: textColor

        ProcessIcon {
            id: iconCell

            anchors.left: parent.left
            anchors.leftMargin: Config.procRowPadX + cells.indent
            anchors.verticalCenter: parent.verticalCenter
            width: Config.procIconSize
            height: Config.procIconSize
            name: cells.name
            icon: cells.icon
            color: cells.nameColor
        }

        // The name gives way first when the three do not fit.
        Row {
            id: nameCell

            anchors.left: iconCell.right
            anchors.leftMargin: Config.gap
            anchors.right: pidCell.left
            anchors.rightMargin: Config.gap
            anchors.verticalCenter: parent.verticalCenter
            spacing: Config.gap

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, nameCell.width - noteText.width - chevronText.width - 2 * Config.gap)
                text: cells.name
                color: cells.nameColor
            }

            Label {
                id: noteText

                anchors.verticalCenter: parent.verticalCenter
                text: cells.note
                color: Config.fgDim
            }

            Label {
                id: chevronText

                anchors.verticalCenter: parent.verticalCenter
                text: cells.chevron
                font.pixelSize: Config.glyphSize
            }
        }

        Label {
            id: pidCell

            anchors.right: cpuCell.left
            anchors.verticalCenter: parent.verticalCenter
            width: Config.procPidWidth
            text: cells.pid
            color: cells.textColor
        }

        Label {
            id: cpuCell

            anchors.right: memCell.left
            anchors.verticalCenter: parent.verticalCenter
            width: Config.procCpuWidth
            text: cells.cpu
            color: cells.textColor
        }

        Label {
            id: memCell

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Config.procMemWidth
            text: cells.mem
            color: cells.textColor
        }
    }

    // Column headings: each sorts by its column; the active one has a chevron.
    component Heading: Item {
        id: heading

        property string label: ""
        property string key: ""
        readonly property bool active: root.sortKey === heading.key

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Config.gap / 2

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: heading.label
                color: heading.active ? Config.fgActive : Config.fgDim
            }

            Label {
                visible: heading.active
                anchors.verticalCenter: parent.verticalCenter
                text: root.sortDescending ? Config.glyphChevronDown : Config.glyphChevronUp
                color: Config.fgActive
                font.pixelSize: Config.glyphSize
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.sortRequested(heading.key)
        }
    }

    Item {
        id: header

        anchors.left: parent.left
        anchors.right: rowArea.right
        anchors.top: parent.top
        height: Config.procRowHeight

        Heading {
            anchors.left: parent.left
            anchors.leftMargin: Config.procRowPadX + Config.procIconSize + Config.gap
            anchors.right: pidHeading.left
            height: parent.height
            label: "Name"
            key: "name"
        }

        Heading {
            id: pidHeading

            anchors.right: cpuHeading.left
            width: Config.procPidWidth
            height: parent.height
            label: "PID"
            key: "pid"
        }

        Heading {
            id: cpuHeading

            anchors.right: memHeading.left
            width: Config.procCpuWidth
            height: parent.height
            label: "CPU %"
            key: "cpu"
        }

        Heading {
            id: memHeading

            anchors.right: parent.right
            width: Config.procMemWidth
            height: parent.height
            label: "Memory"
            key: "mem"
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Config.border
        }
    }

    Item {
        id: rowArea

        anchors.left: parent.left
        anchors.right: scrollbar.left
        anchors.rightMargin: Config.gap
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        clip: true

        Column {
            width: parent.width

            Repeater {
                model: root.shownRows

                Rectangle {
                    id: row

                    required property var modelData
                    required property int index

                    readonly property bool isApp: modelData.isApp === true
                    readonly property bool isChild: modelData.child === true
                    readonly property bool picked: root.selectedApp !== ""
                                                   ? !isChild && modelData.app === root.selectedApp
                                                   : !isApp && modelData.pid === root.selectedPid

                    width: parent.width
                    height: Config.procRowHeight
                    color: picked ? Config.selectedFill : index === root.hoveredIndex ? Config.hoverFill : Config.clear

                    Cells {
                        anchors.fill: parent
                        name: row.modelData.name
                        note: row.isApp ? row.modelData.count + " processes" : row.modelData.zombie ? "zombie" : ""
                        icon: row.modelData.icon
                        chevron: !row.isApp ? "" : row.modelData.open ? Config.glyphChevronUp : Config.glyphChevronDown
                        indent: row.isChild ? Config.procIconSize + Config.gap : 0
                        pid: row.isApp ? "" : row.modelData.pid
                        cpu: row.modelData.cpu.toFixed(1) + "%"
                        mem: Format.bytes(row.modelData.mem)
                        textColor: row.picked ? Config.fgActive : Config.fg
                        nameColor: row.modelData.zombie ? Config.fgDim : textColor
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Config.gridLine
                    }
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: root.rows.length === 0
            text: root.loading ? "Reading processes" : "No process matches"
            color: Config.fgDim
        }

        // One area for the whole list: hover, click and wheel survive the
        // rows being rebuilt every tick.
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: root.hoveredIndex >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

            function indexAt(y) {
                const i = Math.floor(y / Config.procRowHeight);
                return i < root.shownRows.length ? i : -1;
            }

            onPositionChanged: (mouse) => root.hoveredIndex = indexAt(mouse.y)
            onExited: root.hoveredIndex = -1
            onClicked: (mouse) => {
                const i = indexAt(mouse.y);
                if (i >= 0)
                    root.picked(root.shownRows[i]);
            }
            onWheel: (wheel) => {
                // Touchpads send small steps: they add up to whole rows.
                root.wheelRest += wheel.angleDelta.y;
                const steps = Math.trunc(root.wheelRest / Config.procWheelStep);
                root.wheelRest -= steps * Config.procWheelStep;
                root.scrollTo(root.firstRow - steps);
                root.hoveredIndex = indexAt(wheel.y);
            }
        }
    }

    // Thumb over a track, drawn only when the rows overflow; drag to scroll.
    Item {
        id: scrollbar

        anchors.right: parent.right
        anchors.top: rowArea.top
        anchors.bottom: parent.bottom
        width: Config.procScrollbarWidth

        readonly property bool needed: root.rows.length > root.visibleRows

        Rectangle {
            visible: scrollbar.needed
            anchors.fill: parent
            color: Config.barTrack
        }

        Rectangle {
            visible: scrollbar.needed
            width: parent.width
            height: Math.max(Config.procRowHeight, parent.height * root.visibleRows / Math.max(1, root.rows.length))
            y: root.lastFirstRow > 0 ? (parent.height - height) * root.firstRow / root.lastFirstRow : 0
            color: Config.barFill
        }

        MouseArea {
            enabled: scrollbar.needed
            anchors.fill: parent
            anchors.leftMargin: -Config.gap

            function follow(y) {
                root.scrollTo(Math.round(y / height * root.rows.length - root.visibleRows / 2));
            }

            onPressed: (mouse) => follow(mouse.y)
            onPositionChanged: (mouse) => follow(mouse.y)
        }
    }
}
