pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons

Scope {
    id: root
    property var shell: null
    property string outputName: ""
    readonly property var output: Quickshell.screens.find(s => s.name === outputName) ?? null
    readonly property int workspace: output ? Hyprland.monitorFor(output)?.activeWorkspace?.id ?? 0 : 0
    property int openedOn: 0
    property int tab: -1
    property bool expanded: false
    property var stats: null
    readonly property bool allowed: !!shell && !shell.sessionLocked
    readonly property bool stillHere: allowed && workspace > 0 && workspace === openedOn
    onStillHereChanged: if (!stillHere) expanded = false
    onAllowedChanged: if (!allowed) stats = null

    Process {
        id: reader
        property bool pending: false
        onExited: if (pending) {
            pending = false
            Qt.callLater(ipc.refresh)
        }
        command: ["/usr/bin/python3", "-I", Quickshell.env("HOME")
            + "/.config/omarchy/plugins/lidaning.besmart/stats.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.allowed) return
                try { root.stats = JSON.parse(text) }
                catch (e) { root.stats = {error: "offline"} }
            }
        }
    }

    // A confirmed action survives dismissal of the module panel.
    Process {
        id: writer
        property int page: -1
        property double recordId: 0
        property string payload: ""
        stdinEnabled: true
        onStarted: {
            if (payload) write(payload + "\n")
            payload = ""
        }
        function createEntry(index, form) {
            if (!root.allowed || !root.expanded || running || root.tab !== index || ![0, 1].includes(index)) return
            page = index
            recordId = 0
            payload = JSON.stringify(form)
            command = [...reader.command, index === 0 ? "--diary" : "--create-todo"]
            running = true
        }
        function finishPlanTask(taskId) {
            const planId = moduleLoader.item?.planId
            if (!root.allowed || !root.expanded || running || root.tab !== 3
                    || !Number.isSafeInteger(planId) || planId <= 0
                    || !Number.isSafeInteger(taskId) || taskId <= 0) return
            page = 3
            recordId = planId
            command = [...reader.command, "--complete-plan-task", String(planId), String(taskId)]
            running = true
        }
        function finish(index, ident, rating = "") {
            if (!root.allowed || !root.expanded || running || index !== root.tab
                    || ![0, 1, 2].includes(index) || !Number.isSafeInteger(ident) || ident <= 0) return
            if (index === 2 && (!["again", "hard", "ok", "easy"].includes(rating)
                    || moduleLoader.item?.reviewId !== ident)) return
            page = index
            recordId = ident
            const args = index === 2 ? ["--rate", String(ident), rating]
                : ["--complete", index === 0 ? "checkins" : "todos", String(ident)]
            command = ["/usr/bin/python3", "-I", Quickshell.env("HOME")
                + "/.config/omarchy/plugins/lidaning.besmart/stats.py"].concat(args)
            running = true
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let response
                try { response = JSON.parse(text) }
                catch (e) { response = {error: "offline"} }
                if (response.success) ipc.refresh()
                moduleLoader.item?.finished(writer.page, response, writer.recordId)
            }
        }
    }

    Commons.ShellIpc {
        id: ipc
        target: "dotfiles.besmart"
        readonly property bool readerVisible: root.expanded || window.visible
        function preview(): string { return JSON.stringify(root.stats) }
        function refresh(): void {
            if (!root.allowed) return
            if (reader.running) reader.pending = true
            else reader.running = true
        }
        function open(name: string): void { modules(name, -1) }
        function modules(name: string, index: int): void {
            if (index < -1 || index > 3) return
            root.tab = index
            if (!root.allowed) return
            root.outputName = name
            if (!root.workspace) return
            root.openedOn = root.workspace
            root.expanded = true
            refresh()
        }
        function hide(): void { root.expanded = false }
        function status(): string {
            return root.stats ? root.stats.error ?? "ready" : "idle"
        }
    }

    PanelWindow {
        id: window
        screen: root.output
        visible: root.stillHere && (root.expanded || reveal > 0)
        property real reveal: root.expanded ? 1 : 0
        Behavior on reveal {
            NumberAnimation {
                duration: Commons.Style.duration(root.expanded ? 220 : 130)
                easing.type: Easing.OutCubic
            }
        }
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: Commons.Util.alpha(Commons.Color.background, 0.74 * reveal)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "dashboard-besmart"
        WlrLayershell.keyboardFocus: root.expanded ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Shortcut {
            sequence: "Escape"
            enabled: window.visible && !moduleLoader.active
            onActivated: ipc.hide()
        }
        MouseArea {
            anchors.fill: parent
            onClicked: ipc.hide()
        }
        Rectangle {
            anchors.centerIn: parent
            readonly property bool reviewing: !!moduleLoader.item?.reviewId
            width: reviewing ? Math.round(parent.width * 0.75) : Math.min(root.tab >= 0 ? 840 : 760, parent.width - 40)
            height: reviewing ? Math.round(parent.height * 0.75) : Math.min(root.tab >= 0 ? 680 : 560, parent.height - 40)
            radius: 18
            color: Commons.Color.background
            border.color: Commons.Util.alpha(Commons.Color.foreground, 0.25)
            opacity: window.reveal
            scale: 0.965 + 0.035 * window.reveal
            MouseArea { anchors.fill: parent }
            Loader {
                id: moduleLoader
                focus: true
                anchors.fill: parent
                anchors.margins: 20
                active: root.expanded && root.tab >= 0 && !!root.stats?.checkins
                sourceComponent: Modules {
                    saving: writer.running
                    onCreateEntry: (page, form) => writer.createEntry(page, form)
                    onRate: (ident, rating) => writer.finish(2, ident, rating)
                    onCompletePlanTask: taskId => writer.finishPlanTask(taskId)
                    onComplete: (index, ident) => writer.finish(index, ident)
                    stats: root.stats
                    tab: root.tab
                    onSelectTab: index => root.tab = index
                    onDismiss: ipc.hide()
                    onRefresh: ipc.refresh()
                }
            }
            Summary {
                visible: root.tab < 0 || !root.stats?.checkins
                anchors.fill: parent
                anchors.margins: 14
                details: true
                stats: root.stats
                onPressed: ipc.hide()
            }
        }
    }
}
