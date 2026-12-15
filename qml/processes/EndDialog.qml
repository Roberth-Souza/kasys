import QtQuick
import ".."

// "End firefox?" over the page, for a process or an app. Keeps the row it was
// opened for: confirming ends those processes (PID and start time), not
// whatever holds the PIDs by then.
// A click outside, or Cancel, closes it.
Rectangle {
    id: root

    property var target: null

    readonly property bool isApp: root.target !== null && root.target.isApp === true

    signal confirmed(var row)

    function open(row) {
        root.target = row;
        root.visible = true;
    }

    function close() {
        root.visible = false;
        root.target = null;
    }

    visible: false
    color: Config.scrim

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Config.dialogWidth
        height: body.height + 2 * Config.cardPad
        color: Config.menuBg
        border.color: Config.border
        border.width: Config.cardBorderWidth

        // Swallows clicks on the box, so only the scrim cancels.
        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Config.cardPad
            spacing: Config.gap

            Label {
                width: parent.width
                text: root.target ? "End " + root.target.name + "?" : ""
                color: Config.fgActive
                font.pixelSize: Config.fontSizeMedium
            }

            Label {
                width: parent.width
                text: root.target === null ? ""
                      : (root.isApp ? root.target.count + " processes" : "PID " + root.target.pid)
                        + "  ·  " + root.target.user
                color: Config.fgDim
            }

            Label {
                visible: root.isApp && root.target.instances > 1
                width: parent.width
                text: visible ? "Closes " + root.target.instances + " separate instances" : ""
                color: Config.fgActive
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                text: "It is asked to close first, so it can save its work. If it is still "
                      + "running a few seconds later, it is forced to quit and unsaved work is lost."
            }

            Item {
                width: parent.width
                height: Config.buttonHeight + Config.gap

                Row {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    spacing: Config.gap

                    TextButton {
                        text: "Cancel"
                        onClicked: root.close()
                    }

                    TextButton {
                        text: root.isApp ? "End app" : "End process"
                        glyph: Config.glyphEnd
                        strong: true
                        onClicked: {
                            root.confirmed(root.target);
                            root.close();
                        }
                    }
                }
            }
        }
    }
}
