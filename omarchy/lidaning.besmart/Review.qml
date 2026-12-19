pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

Item {
    id: page
    required property double recordId
    required property bool saving
    required property var strings
    signal back()
    signal grade(string rating)
    property var note: null
    property string error: ""
    readonly property var ratings: ["again", "hard", "ok", "easy"]
    readonly property bool canRate: !!note && !note.done && !saving && !error
    function n(number) { return Commons.I18n.formatNumber(number) }
    function gap(days) {
        if (days < 30) return strings.t("days").arg(n(days))
        if (days < 365) return strings.t("months").arg(n(Math.round(days / 30)))
        return strings.t("years").arg(Commons.I18n.formatNumber(days / 365, 1))
    }
    function load() {
        if (reader.running || saving || !recordId) return
        error = ""
        note = null
        reader.running = true
    }
    function failed(reason) {
        error = reason === "login" ? "login" : "gradeFailed"
    }
    function scroll(delta) {
        notes.cancelFlick()
        notes.contentY = Math.max(notes.originY, Math.min(notes.originY + notes.contentHeight - notes.height,
            notes.contentY + delta))
    }
    Component.onCompleted: {
        forceActiveFocus()
        load()
    }
    Process {
        id: reader
        command: ["/usr/bin/python3", "-I", Quickshell.env("HOME")
            + "/.config/omarchy/plugins/lidaning.besmart/stats.py", "--review", String(page.recordId)]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text)
                    if (result.error) page.error = result.error === "login" ? "login" : "reviewFailed"
                    else page.note = result
                } catch (e) { page.error = "reviewFailed" }
            }
        }
    }
    Timer { id: prefix; interval: 650 }
    Keys.onPressed: event => {
        const key = event.key
        const gg = prefix.running && key === Qt.Key_G
        prefix.stop()
        if (event.modifiers === Qt.ControlModifier && (key === Qt.Key_U || key === Qt.Key_D))
            scroll((key === Qt.Key_U ? -1 : 1) * notes.height / 2)
        else if (event.modifiers === Qt.ShiftModifier && key === Qt.Key_G) notes.positionViewAtEnd()
        else if (event.modifiers !== Qt.NoModifier) return
        else if (key === Qt.Key_G) {
            if (gg) notes.positionViewAtBeginning()
            else prefix.start()
        } else if (key === Qt.Key_J || key === Qt.Key_Down) scroll(45)
        else if (key === Qt.Key_K || key === Qt.Key_Up) scroll(-45)
        else if (key === Qt.Key_Space || key === Qt.Key_PageDown) scroll(notes.height * 0.85)
        else if (key === Qt.Key_PageUp) scroll(-notes.height * 0.85)
        else if (key === Qt.Key_Escape || key === Qt.Key_Q || key === Qt.Key_Backspace) {
            if (!event.isAutoRepeat) back()
        } else if (key === Qt.Key_R && !event.isAutoRepeat) load()
        else if (key >= Qt.Key_1 && key <= Qt.Key_4) {
            if (canRate && !event.isAutoRepeat) grade(ratings[key - Qt.Key_1])
        } else return
        event.accepted = true
    }

    Rectangle {
        id: backButton
        width: backLabel.width + 22
        height: 34
        radius: 8
        color: Commons.Util.alpha(Commons.Color.foreground, pointer.containsMouse ? 0.16 : 0.07)
        SmartText { id: backLabel; anchors.centerIn: parent; text: page.strings.t("back") }
        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.back()
        }
    }
    SmartText {
        x: backButton.width + 16
        width: parent.width - x
        height: 34
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 19
        font.bold: true
        text: page.note?.title ?? ""
    }
    SmartText {
        y: 46
        color: "#c58cfa"
        text: page.note ? page.strings.t("reviewNumber").arg(page.n(page.note.number)) : ""
    }
    SmartText {
        y: 46
        anchors.right: parent.right
        opacity: 0.7
        text: page.strings.t("reviewHelp")
    }
    ListView {
        id: notes
        anchors.horizontalCenter: parent.horizontalCenter
        y: 78
        width: Math.min(parent.width - 8, 1216)
        height: Math.max(0, footer.y - y - 10)
        clip: true
        spacing: 14
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: page.note?.blocks ?? []
        delegate: NoteBlock {
            width: notes.width - 16
            links: page.note?.links ?? []
        }
        SmartText {
            anchors.centerIn: parent
            visible: !notes.count
            text: page.strings.t(page.error || (page.note ? "noContent" : "loading"))
        }
    }
    Column {
        id: footer
        width: parent.width
        anchors.bottom: parent.bottom
        spacing: 6
        Rectangle { width: parent.width; height: 1; color: Commons.Util.alpha(Commons.Color.foreground, 0.14) }
        SmartText {
            anchors.horizontalCenter: parent.horizontalCenter
            font.bold: true
            text: page.strings.t(page.saving ? "saving" : page.note?.done ? "already" : "question")
        }
        SmartText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            opacity: 0.8
            text: {
                const d = page.note
                if (!d) return ""
                if (page.error) return page.strings.t(page.error)
                if (d.recall === null) return page.strings.t("first")
                return page.strings.t("recall").arg(page.n(Math.round(d.recall*100))).arg(page.n(d.reps)).arg(page.n(d.lapses))
            }
        }
        Row {
            width: parent.width
            spacing: 8
            Repeater {
                model: page.ratings
                Rectangle {
                    id: button
                    required property string modelData
                    required property int index
                    readonly property color ink: ["#ec8a8a", "#ec8a5f", "#fabf40", "#4fd6a0"][index]
                    width: (footer.width - 24) / 4
                    height: 56
                    radius: 11
                    opacity: page.canRate ? 1 : 0.45
                    border.color: Commons.Util.alpha(ink, 0.52)
                    color: Commons.Util.alpha(ink, hover.containsMouse ? 0.24 : 0.12)
                    Accessible.role: Accessible.Button
                    Accessible.name: title.text
                    Accessible.onPressAction: if (page.canRate) page.grade(modelData)
                    SmartText {
                        id: title
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 8
                        font.pixelSize: 14
                        font.bold: true
                        color: button.ink
                        text: page.strings.t("ratingKey").arg(page.n(button.index + 1)).arg(page.strings.t(button.modelData))
                    }
                    SmartText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 31
                        color: button.ink
                        text: page.note ? page.gap(page.note.preview[button.index]) : "–"
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        enabled: page.canRate
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.grade(button.modelData)
                    }
                }
            }
        }
    }
}
