import QtQuick
import ".."
import "apps.js" as Apps

// The Processes tab: CPU | Memory | Processes | Threads, the search and user
// filter, then the list beside the picked process. Kernel threads are left
// out by the bridge; sorting, filtering and grouping by app happen here.
Item {
    id: root

    // One read per tick: every binding below uses this copy.
    readonly property var all: monitor.processList

    property string query: ""
    property string userFilter: "All"
    property string sortKey: "cpu"
    property bool sortDescending: true
    // One row per app instead of one per process.
    property bool appsMode: false
    // Apps opened in the list, as { app: true }. Replaced, never changed in place.
    property var openedApps: ({})
    // The picked app, or "" when a single process is picked. selectedPid is
    // then its main process.
    property string selectedApp: ""
    property int selectedPid: -1
    // The picked process's name, kept to say it exited once it is gone.
    property string selectedName: ""

    readonly property var compare: root.comparator(root.sortKey, root.sortDescending)
    readonly property var matching: root.filtered(root.all, root.query, root.userFilter)
    // rows for the list; how many processes or apps are in it, out of how many.
    readonly property var listing: root.appsMode
                                   ? Apps.rows(root.all, root.matching, root.compare, root.openedApps)
                                   : {
                                       "rows": root.matching.slice().sort(root.compare),
                                       "shown": root.matching.length,
                                       "total": root.all.length
                                   }
    readonly property var rows: root.listing.rows
    readonly property var selected: root.selectedApp !== "" ? Apps.find(root.all, root.selectedApp)
                                                            : root.find(root.all, root.selectedPid)
    readonly property var users: root.userOptions(root.all)
    readonly property int listHeight: height - Config.procStatHeight - Config.procToolbarHeight
                                      - 2 * Config.blockGap

    // Typing is done: keys go back to the window (j / k between pages).
    signal releaseFocus()

    function filtered(all, query, user) {
        const q = query.trim().toLowerCase();
        return all.filter(p => (user === "All" || p.user === user)
                          && (q === "" || p.name.toLowerCase().includes(q)
                              || String(p.pid).startsWith(q)
                              || p.cmdline.toLowerCase().includes(q)));
    }

    // Ties break on the PID, so equal rows keep their place between ticks.
    function comparator(key, descending) {
        const sign = descending ? -1 : 1;
        return (a, b) => {
            const order = key === "name" ? a.name.toLowerCase().localeCompare(b.name.toLowerCase())
                                         : a[key] - b[key];
            return order !== 0 ? sign * order : a.pid - b.pid;
        };
    }

    function peak(list) { return list.reduce((top, v) => Math.max(top, v), 0); }

    function find(all, pid) {
        for (let i = 0; i < all.length; i++) {
            if (all[i].pid === pid)
                return all[i];
        }
        return null;
    }

    // "All", the user's own name, then everyone else by name.
    function userOptions(all) {
        const names = {};
        let own = "";
        for (let i = 0; i < all.length; i++) {
            names[all[i].user] = true;
            if (all[i].own)
                own = all[i].user;
        }
        const others = Object.keys(names).filter(name => name !== own).sort();
        return ["All"].concat(own === "" ? [] : [own], others);
    }

    function pick(row) {
        root.selectedApp = row.isApp ? row.app : "";
        root.selectedPid = row.pid;
        root.selectedName = row.name;
        root.releaseFocus();
    }

    // A click on an app picks it and opens or closes it.
    function activate(row) {
        root.pick(row);
        if (row.isApp)
            root.openedApps = Object.assign({}, root.openedApps, { [row.app]: !root.openedApps[row.app] });
    }

    // The pick follows: a process becomes its app, an app its main process.
    function setAppsMode(on) {
        if (on === root.appsMode)
            return;
        const row = root.selected === null ? null
                                           : on ? Apps.find(root.all, root.selected.app)
                                                : root.find(root.all, root.selected.pid);
        root.appsMode = on;
        list.scrollTo(0);
        if (row !== null)
            root.pick(row);
        else
            root.selectedApp = "";
        root.releaseFocus();
    }

    // Names read A to Z first; numbers biggest first.
    function sortBy(key) {
        if (root.sortKey === key)
            root.sortDescending = !root.sortDescending;
        else
            root.sortDescending = key !== "name" && key !== "pid";
        root.sortKey = key;
        root.releaseFocus();
    }

    // Opens on the busiest process.
    onRowsChanged: {
        if (root.selectedPid < 0 && root.rows.length > 0)
            root.pick(root.rows[0]);
    }
    onSelectedChanged: {
        if (root.selected !== null)
            root.selectedName = root.selected.name;
    }

    Column {
        anchors.fill: parent
        spacing: Config.blockGap

        Row {
            id: stats

            readonly property int cardWidth: (Config.pageWidth - 3 * Config.blockGap) / 4

            spacing: Config.blockGap

            ProcessStatCard {
                width: stats.cardWidth
                height: Config.procStatHeight
                title: "CPU"
                glyph: Config.glyphCpu
                value: Format.percent(monitor.cpuUsage)
                detail: Format.ghz(monitor.cpuFreq)
                history: monitor.cpuHistory
            }

            ProcessStatCard {
                readonly property var used: Format.usedOfTotal(monitor.memUsed, monitor.memTotal)

                width: stats.cardWidth
                height: Config.procStatHeight
                title: "Memory"
                glyph: Config.glyphMemory
                glyphSize: Config.iconSizeWide
                value: Format.percent(monitor.memPercent)
                detail: used.used + used.total
                history: monitor.memHistory
            }

            ProcessStatCard {
                width: stats.cardWidth
                height: Config.procStatHeight
                title: "Processes"
                glyph: Config.glyphProcesses
                value: root.all.length > 0 ? Format.count(root.all.length) : Format.missing
                history: monitor.processCountHistory
                maxValue: Format.niceCeil(root.peak(history), 1)
            }

            ProcessStatCard {
                readonly property int threads: root.all.reduce((sum, p) => sum + p.threads, 0)

                width: stats.cardWidth
                height: Config.procStatHeight
                title: "Threads"
                glyph: Config.glyphThreads
                value: root.all.length > 0 ? Format.count(threads) : Format.missing
                history: monitor.threadCountHistory
                maxValue: Format.niceCeil(root.peak(history), 1)
            }
        }

        Rectangle {
            width: Config.pageWidth
            height: Config.procToolbarHeight
            color: Config.cardBg
            border.color: Config.border
            border.width: Config.cardBorderWidth

            Row {
                anchors.left: parent.left
                anchors.leftMargin: Config.cardPad
                anchors.verticalCenter: parent.verticalCenter
                height: Config.procFieldHeight
                spacing: Config.blockGap

                ModeSwitch {
                    height: parent.height
                    options: ["Processes", "Apps"]
                    current: root.appsMode ? "Apps" : "Processes"
                    onPicked: (option) => root.setAppsMode(option === "Apps")
                }

                SearchField {
                    width: Config.procSearchWidth
                    height: parent.height
                    placeholder: "Search processes (name, PID, command line)"
                    onTextChanged: root.query = text
                }

                Item {
                    width: Config.gap
                    height: 1
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "User"
                    color: Config.fgDim
                }

                Dropdown {
                    options: root.users
                    current: root.userFilter
                    menuWidth: Config.procUserMenuWidth
                    optionHeight: Config.procUserOptionHeight
                    onPicked: (option) => {
                        root.userFilter = option;
                        root.releaseFocus();
                    }
                }
            }

            // How much of the list the filters leave.
            Label {
                visible: root.all.length > 0 && root.listing.shown !== root.listing.total
                anchors.right: parent.right
                anchors.rightMargin: Config.cardPad
                anchors.verticalCenter: parent.verticalCenter
                text: Format.count(root.listing.shown) + " of " + Format.count(root.listing.total)
                      + (root.appsMode ? " apps" : " processes")
                color: Config.fgDim
            }
        }

        Row {
            spacing: Config.blockGap

            ProcessList {
                id: list

                width: Config.procListWidth
                height: root.listHeight
                rows: root.rows
                loading: root.all.length === 0
                selectedPid: root.selectedPid
                selectedApp: root.selectedApp
                sortKey: root.sortKey
                sortDescending: root.sortDescending
                onPicked: (row) => root.activate(row)
                onSortRequested: (key) => root.sortBy(key)
            }

            ProcessDetail {
                width: Config.pageWidth - Config.procListWidth - Config.blockGap
                height: root.listHeight
                process: root.selected
                // Only once the list is in: right after an opening it is empty.
                endedName: root.selectedName
                endedPid: root.selected === null && root.all.length > 0 ? root.selectedPid : -1
                onEndRequested: dialog.open(root.selected)
            }
        }
    }

    EndDialog {
        id: dialog

        anchors.fill: parent
        onConfirmed: (row) => {
            if (row.isApp)
                monitor.endApp(row.app, row.members);
            else
                monitor.endProcess(row.pid, row.startedKey);
        }
    }
}
