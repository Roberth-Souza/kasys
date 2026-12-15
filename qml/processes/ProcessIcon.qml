import QtQuick
import ".."

// The app's own icon in grey when it has one, else a glyph for the process.
Item {
    id: root

    property string name: ""
    // Theme icon name or image path from the bridge; "" for none.
    property string icon: ""
    property int glyphSize: Config.glyphSize
    property color color: Config.fg

    function glyphFor(name) {
        const exact = Config.processGlyphs[name];
        if (exact !== undefined)
            return exact;
        for (const [prefix, glyph] of Config.processGlyphPrefixes) {
            if (name.startsWith(prefix))
                return glyph;
        }
        return Config.glyphProcessOther;
    }

    Image {
        id: image

        anchors.fill: parent
        visible: status === Image.Ready
        source: root.icon === "" ? "" : "image://appicon/" + encodeURIComponent(root.icon)
        sourceSize: Qt.size(root.width, root.height)
        fillMode: Image.PreserveAspectFit
        smooth: true
    }

    Label {
        visible: !image.visible
        anchors.centerIn: parent
        elide: Text.ElideNone
        text: root.glyphFor(root.name)
        color: root.color
        font.pixelSize: root.glyphSize
    }
}
