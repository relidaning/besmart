pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

Item {
    id: plan
    required property double recordId
    required property var strings
    required property bool saving
    signal completeTask(double taskId)
    property string message: ""
    function finished(response) {
        message = response.success ? "saved" : response.error === "login" ? "login" : "saveFailed"
        clearMessage.restart()
        if (response.success) reader.running = true
    }
    Timer { id: clearMessage; interval: 3500; onTriggered: plan.message = "" }
    signal back()
    signal web()
    property var dataResult: null
    focus: true
    Component.onCompleted: forceActiveFocus()

    Process {
        id: reader
        command: ["/usr/bin/python3", "-I", Quickshell.env("HOME")
            + "/.config/omarchy/plugins/lidaning.besmart/stats.py", "--plan", String(plan.recordId)]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const selected = plan.dataResult?.items?.[tasks.currentIndex]?.id
                try { plan.dataResult = JSON.parse(text) }
                catch (e) { plan.dataResult = {error: "offline"} }
                const index = plan.dataResult.items?.findIndex(item => item.id === selected) ?? -1
                if (index >= 0) tasks.currentIndex = index
            }
        }
    }
    Timer { id: prefix; interval: 650 }
    Keys.onPressed: event => {
        const key = event.key
        const gg = prefix.running && key === Qt.Key_G
        prefix.stop()
        let index = tasks.currentIndex
        if (event.modifiers === Qt.ControlModifier && (key === Qt.Key_D || key === Qt.Key_U)) {
            index += (key === Qt.Key_D ? 1 : -1) * Math.max(1, Math.floor(tasks.height / 130))
        } else if (event.modifiers === Qt.ShiftModifier && key === Qt.Key_G) index = tasks.count - 1
        else if (event.modifiers !== Qt.NoModifier) return
        else if (key === Qt.Key_Escape || key === Qt.Key_Backspace || key === Qt.Key_Q) {
            event.accepted = true
            plan.back()
            return
        } else if (key === Qt.Key_R) {
            if (!reader.running && !saving && !event.isAutoRepeat) {
                message = ""
                reader.running = true
            }
        } else if (key === Qt.Key_Space) {
            const task = dataResult?.items?.[index]
            if (!event.isAutoRepeat && !reader.running && !saving && task && !task.group && !task.done) {
                message = ""
                completeTask(task.id)
            }
        } else if (key === Qt.Key_G) {
            if (gg) index = 0
            else prefix.start()
        } else if (key === Qt.Key_J || key === Qt.Key_Down) index++
        else if (key === Qt.Key_K || key === Qt.Key_Up) index--
        else return
        event.accepted = true
        if (tasks.count) tasks.currentIndex = Math.max(0, Math.min(index, tasks.count - 1))
    }

    component LinkButton: Rectangle {
        required property string label
        signal execute()
        width: caption.implicitWidth + 24
        height: 34
        radius: 8
        color: Commons.Util.alpha(Commons.Color.foreground, pointer.containsMouse ? 0.16 : 0.07)
        SmartText { id: caption; anchors.centerIn: parent; text: parent.label }
        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.execute()
        }
    }
    LinkButton { id: backButton; label: plan.strings.t("backPlans"); onExecute: plan.back() }
    LinkButton { id: webButton; anchors.right: parent.right; label: plan.strings.t("web"); onExecute: plan.web() }
    SmartText {
        anchors.left: backButton.right
        anchors.right: webButton.left
        anchors.margins: 16
        anchors.verticalCenter: backButton.verticalCenter
        font.bold: true
        font.pixelSize: 19
        text: plan.dataResult?.title ?? ""
    }
    ListView {
        id: tasks
        anchors.fill: parent
        anchors.topMargin: 46
        anchors.bottomMargin: 32
        clip: true
        spacing: 5
        highlightMoveDuration: 0
        ScrollBar.vertical: ScrollBar {}
        model: plan.dataResult?.items ?? []
        header: SmartText {
            width: tasks.width - 16
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            bottomPadding: 12
            text: [plan.dataResult?.dates, plan.dataResult?.description].filter(Boolean).join("\n")
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            x: Math.min(modelData.depth * 20, tasks.width / 3)
            width: tasks.width - x - 12
            height: details.implicitHeight + 18
            radius: 8
            border.color: ListView.isCurrentItem ? Commons.Color.accent : "transparent"
            color: Commons.Util.alpha(modelData.group ? Commons.Color.accent : Commons.Color.foreground,
                                      ListView.isCurrentItem ? 0.15 : 0.055)
            SmartText {
                x: 11; y: 9
                color: Commons.Color.accent
                text: row.modelData.done ? "✓" : "○"
            }
            Column {
                id: details
                x: 34; y: 9
                width: parent.width - 48
                spacing: 3
                SmartText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                    font.bold: row.modelData.group
                    font.pixelSize: 14
                    font.strikeout: row.modelData.done
                    text: row.modelData.title
                }
                SmartText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                    visible: !!text
                    text: row.modelData.content
                }
                SmartText { text: row.modelData.meta; opacity: 0.75 }
            }
            TapHandler { onTapped: tasks.currentIndex = row.index }
        }
    }
    SmartText {
        anchors.centerIn: parent
        visible: !tasks.count
        text: plan.strings.t(!plan.dataResult ? "loading" : plan.dataResult.error ?? "noItems")
    }
    SmartText {
        anchors.bottom: parent.bottom
        width: parent.width
        opacity: 0.85
        text: plan.strings.t(plan.saving ? "saving" : reader.running ? "loading" : plan.message || "planHelp")
    }
}
