import QtQuick
import ".."

// The picked process: name, PID and owner; CPU, memory, threads and start;
// its own last minute of CPU and memory; where it came from; End process.
// For an app: the totals of its processes, and the rest from its main one.
Card {
    id: root

    // A row of monitor.processList, an app row (isApp), or null.
    property var process: null
    // Name and PID of the picked process once it has exited (process null).
    property string endedName: ""
    property int endedPid: -1

    readonly property bool isApp: root.process !== null && root.process.isApp === true
    readonly property var cpuHistory: root.process === null ? []
                                      : root.isApp ? monitor.appCpuHistory(root.process.app)
                                                   : monitor.processCpuHistory(root.process.pid)
    readonly property var memHistory: root.process === null ? []
                                      : root.isApp ? monitor.appMemHistory(root.process.app)
                                                   : monitor.processMemHistory(root.process.pid)
    // The last End process / End app was about this one, alone or as part of its app.
    readonly property bool endTarget: root.process !== null
                                      && (monitor.endAppKey === root.process.app
                                          || (!root.isApp && monitor.endPid === root.process.pid))
    readonly property bool busy: monitor.endState === "ending"

    // Why End process is off, or what came of it; "" when there is nothing to say.
    readonly property string endNote: {
        const p = root.process;
        if (p === null)
            return "";
        if (p.isKasys)
            return "This is kasys itself";
        if (!p.own)
            return "Another user's process";
        if (p.zombie)
            return "Zombie: it has already exited";
        if (root.busy)
            return root.endTarget ? "Asked to close, forced in a few seconds"
                                  : "Another one is still ending";
        if (root.endTarget && monitor.endState === "gone")
            return "It had already exited";
        if (root.endTarget && monitor.endState === "denied")
            return "Not allowed";
        return "";
    }

    signal endRequested()

    function percentLabel(v) { return Format.number(v) + "%"; }

    function executable(p) {
        if (p.exe !== "")
            return p.exe;
        if (p.zombie)
            return "None: the process has exited";
        return p.own ? "No executable" : "Restricted: another user's process";
    }

    function parentText(p) {
        if (p.ppid === 0)
            return "None";
        return p.parentName === "" ? String(p.ppid) : p.ppid + " (" + p.parentName + ")";
    }

    component Rule: Rectangle {
        width: parent.width
        height: 1
        color: Config.border
    }

    // Small dim label over a value, one of the four under the name.
    component Stat: Column {
        property string label: ""
        property string value: ""

        Label {
            width: parent.width
            height: Config.procStatLabelHeight
            text: parent.label
            color: Config.fgDim
            font.pixelSize: Config.fontSizeSmall
        }

        Label {
            width: parent.width
            height: Config.procStatValueHeight
            verticalAlignment: Text.AlignVCenter
            text: parent.value
            color: Config.fgActive
            font.pixelSize: Config.fontSizeMedium
        }
    }

    component Info: Row {
        id: info

        property string label: ""
        property string value: ""
        property bool dim: false
        property int lines: 1

        width: parent.width

        Label {
            width: Config.procInfoLabelWidth
            height: Config.procInfoRowHeight
            verticalAlignment: Text.AlignVCenter
            text: info.label
            color: Config.fgDim
        }

        Label {
            width: parent.width - Config.procInfoLabelWidth
            topPadding: (Config.procInfoRowHeight - Config.procCmdlineLineHeight) / 2
            lineHeightMode: Text.FixedHeight
            lineHeight: Config.procCmdlineLineHeight
            wrapMode: info.lines > 1 ? Text.WrapAnywhere : Text.NoWrap
            maximumLineCount: info.lines
            text: info.value
            color: info.dim ? Config.fgDim : Config.fg
        }
    }

    // A labelled graph: name and current value over the plot.
    component History: Column {
        id: history

        property string label: ""
        property string note: ""
        property string value: ""
        property alias graph: plot

        spacing: Config.statGap

        Item {
            width: parent.width
            height: Config.procGraphHeadHeight

            Label {
                id: historyLabel

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: history.label
                color: Config.fg
            }

            Label {
                anchors.left: historyLabel.right
                anchors.leftMargin: Config.gap
                anchors.verticalCenter: parent.verticalCenter
                text: history.note
                color: Config.fgDim
                font.pixelSize: Config.fontSizeSmall
            }

            Label {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: history.value
                color: Config.fgActive
            }
        }

        Graph {
            id: plot

            width: parent.width
            height: history.height - Config.procGraphHeadHeight - history.spacing
        }
    }

    Column {
        id: top

        visible: root.process !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Config.partRuleGap

        Row {
            width: parent.width
            spacing: Config.blockGap

            ProcessIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: Config.procDetailIconSize
                height: Config.procDetailIconSize
                name: root.process ? root.process.name : ""
                icon: root.process ? root.process.icon : ""
                glyphSize: Config.procDetailGlyphSize
                color: Config.fgActive
            }

            Column {
                width: parent.width - Config.procDetailIconSize - parent.spacing

                Label {
                    width: parent.width
                    height: Config.procNameHeight
                    verticalAlignment: Text.AlignVCenter
                    text: root.process ? root.process.name : ""
                    color: Config.fgActive
                    font.pixelSize: Config.procNameSize
                }

                Label {
                    width: parent.width
                    text: root.process === null ? ""
                          : (root.isApp ? root.process.count + " processes" : "PID " + root.process.pid)
                            + "  ·  " + root.process.user
                    color: Config.fgDim
                }
            }
        }

        Rule {}

        Row {
            id: stats

            // Four stats and three rules between them.
            readonly property int cellWidth: (width - 3 - 6 * Config.blockGap - Config.procStartedWidth) / 3

            width: parent.width
            height: Config.procStatLabelHeight + Config.procStatValueHeight
            spacing: Config.blockGap

            Stat {
                width: stats.cellWidth
                label: "CPU"
                value: root.process ? root.process.cpu.toFixed(1) + "%" : ""
            }

            Rule { width: 1; height: parent.height }

            Stat {
                width: stats.cellWidth
                label: "Memory"
                value: root.process ? Format.bytes(root.process.mem) : ""
            }

            Rule { width: 1; height: parent.height }

            Stat {
                width: stats.cellWidth
                label: "Threads"
                value: root.process ? Format.count(root.process.threads) : ""
            }

            Rule { width: 1; height: parent.height }

            Stat {
                width: Config.procStartedWidth
                label: "Started"
                value: root.process ? Format.clock(root.process.started) : ""
            }
        }

        Rule {}
    }

    // The two graphs split whatever the text above and below leaves.
    Column {
        id: graphs

        visible: root.process !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: top.bottom
        anchors.topMargin: Config.sectionGap
        anchors.bottom: bottom.top
        anchors.bottomMargin: Config.sectionGap
        spacing: Config.sectionGap

        History {
            width: parent.width
            height: (graphs.height - graphs.spacing) / 2
            label: "CPU"
            value: root.process ? root.process.cpu.toFixed(1) + "%" : ""
            graph.values: root.cpuHistory
            // Most processes idle near 0: a fixed 0..100 would draw a flat line.
            graph.maxValue: Math.min(100, Format.niceCeil(graph.peak(root.cpuHistory), 1))
            graph.formatLabel: root.percentLabel
        }

        History {
            width: parent.width
            height: (graphs.height - graphs.spacing) / 2
            label: "Memory"
            // Each process counts what it shares with the others (RSS).
            note: root.isApp ? "shared memory counted more than once" : ""
            value: root.process ? Format.bytes(root.process.mem) : ""
            graph.values: root.memHistory
            graph.maxValue: 0
            graph.labelWidth: Config.rateLabelWidth
            graph.formatLabel: Format.bytes
        }
    }

    Column {
        id: bottom

        visible: root.process !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Config.partRuleGap

        Rule {}

        Info {
            label: "Executable"
            value: root.process ? root.executable(root.process) : ""
            dim: root.process !== null && root.process.exe === ""
        }

        Info {
            label: "Parent"
            value: root.process ? root.parentText(root.process) : ""
            dim: root.process !== null && root.process.ppid === 0
        }

        Info {
            height: Config.procCmdlineLines * Config.procCmdlineLineHeight
            label: "Command line"
            value: root.process ? (root.process.cmdline || "None") : ""
            dim: root.process !== null && root.process.cmdline === ""
            lines: Config.procCmdlineLines
        }

        Rule {}

        Row {
            width: parent.width
            spacing: Config.blockGap

            TextButton {
                id: endButton

                text: root.busy && root.endTarget ? "Ending" : root.isApp ? "End app" : "End process"
                glyph: Config.glyphEnd
                enabled: root.process !== null && root.process.own && !root.process.isKasys
                         && !root.process.zombie && !root.busy
                onClicked: root.endRequested()
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - endButton.width - parent.spacing
                text: root.endNote
                color: Config.fgDim
            }
        }
    }

    Column {
        visible: root.process === null
        anchors.centerIn: parent
        spacing: Config.gap

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.endedPid >= 0 ? root.endedName + " has exited" : "No process selected"
            color: Config.fg
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.endedPid >= 0 ? "PID " + root.endedPid + " · pick another one in the list"
                                     : "Pick one in the list"
            color: Config.fgDim
        }
    }
}
