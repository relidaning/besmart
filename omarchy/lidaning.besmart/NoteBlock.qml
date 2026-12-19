pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons

Rectangle {
    id: block
    required property var modelData
    required property var links
    readonly property string kind: modelData.kind
    readonly property bool inset: kind === "code" || kind === "blockquote"
    readonly property bool heading: kind === "heading"
    readonly property bool picture: kind === "image" && !!modelData.image
    readonly property int padding: inset ? 16 : 0
    height: kind === "thematicBreak" ? 1 : picture && photo.status !== Image.Error
        ? photo.height : body.implicitHeight + 2 * padding + (heading ? 12 : 0)
    radius: 8
    color: kind === "thematicBreak" ? Commons.Util.alpha(Commons.Color.foreground, 0.2)
        : inset ? Commons.Util.alpha(kind === "blockquote" ? "#a854f7" : Commons.Color.foreground, 0.075) : "transparent"
    Rectangle {
        visible: block.kind === "blockquote"
        width: 3; height: parent.height
        radius: 2
        color: "#a854f7"
    }
    Image {
        id: photo
        anchors.horizontalCenter: parent.horizontalCenter
        asynchronous: true
        cache: false
        source: block.picture ? block.modelData.image : ""
        sourceSize.width: 1600
        sourceSize.height: 1200
        width: Math.min(parent.width, implicitWidth, block.modelData.width ?? 1600)
        height: implicitWidth ? width * implicitHeight / implicitWidth : 0
        fillMode: Image.PreserveAspectFit
    }
    TextEdit {
        id: body
        x: block.padding
        y: block.padding + (block.heading ? 12 : 0)
        width: parent.width - 2 * x
        readOnly: true
        activeFocusOnPress: false
        selectByMouse: true
        wrapMode: TextEdit.Wrap
        // Only renderer-generated markup uses rich text. Raw fallback and
        // image descriptions always stay plain, even if they contain tags.
        textFormat: block.modelData.html !== undefined ? TextEdit.RichText : TextEdit.PlainText
        text: block.modelData.html ?? block.modelData.text ?? (photo.status === Image.Error || !block.picture ? block.modelData.alt : "") ?? ""
        color: Commons.Color.foreground
        selectionColor: Commons.Util.alpha(Commons.Color.accent, 0.4)
        selectedTextColor: Commons.Color.foreground
        font.family: block.kind === "code" ? Commons.Style.font.family : "sans-serif"
        font.pixelSize: block.heading ? [30,25,21,19,18,17][block.modelData.depth-1]
            : block.kind === "code" ? 15 : 17
        palette.link: Commons.Color.accent
        onLinkActivated: link => {
            if (!/^link:[0-9]+$/.test(link)) return
            const url = block.links[Number(link.slice(5))]
            if (/^https?:\/\//i.test(url)) Qt.openUrlExternally(url)
        }
    }
}
