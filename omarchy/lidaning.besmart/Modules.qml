pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

Item {
    id: panel
    required property var stats
    required property int tab
    signal dismiss()
    signal rate(double ident, string rating)
    property double reviewId: 0
    function backToList() {
        reviewId = 0
        forceActiveFocus()
        moveTo(selection)
    }
    signal refresh()
    signal selectTab(int index)
    readonly property var paths: ["checkin", "todos", "review", "plans"]
    property var result: null
    Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }
    required property bool saving
    signal complete(int index, double ident)
    property string message: ""
    property int selection: 0
    readonly property var filtered: {
        const query = search.text.trim().toLowerCase()
        return (result?.items ?? []).filter(item => (item.title + " " + item.meta).toLowerCase().includes(query))
    }
    readonly property var current: filtered[selection]
    focus: true

    function moveTo(index) {
        selection = Math.max(0, Math.min(index, filtered.length - 1))
        if (current) list.positionViewAtIndex(selection, ListView.Contain)
    }
    function changeTab(index) {
        forceActiveFocus()
        selectTab((index + paths.length) % paths.length)
    }
    function reloadPage() {
        message = ""
        refresh()
        load()
    }
    function confirm() {
        if (!current || reader.running || reader.pending || saving) return
        if (tab === 2) {
            reviewId = current.id
        } else if (tab === 3) {
            openWeb(current.id)
        } else if (!current.done) {
            message = ""
            complete(tab, current.id)
        }
    }
    function finished(page, response, ident) {
        if (page === 2 && reviewId === ident) {
            if (!response.success) {
                detail.item?.failed(response.error)
                return
            }
            backToList()
        }
        if (response.success) {
            message = response.next ? catalog.t("scheduled").arg(response.next)
                : catalog.t(response.already ? "already" : "saved")
            if (page === tab || (page === 1 && tab === 0)) load()
        } else {
            message = catalog.t(response.error === "login" ? "login" : "saveFailed")
        }
        clearMessage.restart()
    }
    Timer { id: clearMessage; interval: 3500; onTriggered: panel.message = "" }
    Timer { id: prefix; interval: 650 }
    Keys.onPressed: event => {
        if (reviewId || search.activeFocus) return
        const key = event.key
        const mods = event.modifiers
        const gg = prefix.running && key === Qt.Key_G
        prefix.stop()
        if (mods === Qt.ControlModifier && (key === Qt.Key_D || key === Qt.Key_U)) {
            moveTo(selection + (key === Qt.Key_D ? 1 : -1) * Math.max(1, Math.floor(list.height / 112)))
        } else if (mods === Qt.ShiftModifier && key === Qt.Key_G) {
            moveTo(filtered.length - 1)
        } else if (mods !== Qt.NoModifier) return
        else if (key === Qt.Key_G) {
            if (gg) moveTo(0)
            else prefix.start()
        } else if (key === Qt.Key_J || key === Qt.Key_Down) moveTo(selection + 1)
        else if (key === Qt.Key_K || key === Qt.Key_Up) moveTo(selection - 1)
        else if (key === Qt.Key_H || key === Qt.Key_BracketLeft) changeTab(tab - 1)
        else if (key === Qt.Key_L || key === Qt.Key_BracketRight) changeTab(tab + 1)
        else if (key === Qt.Key_Slash) {
            search.forceActiveFocus()
            search.selectAll()
        } else if (key === Qt.Key_Escape && search.text) search.clear()
        else if (key === Qt.Key_Q || key === Qt.Key_Escape) dismiss()
        else if (key === Qt.Key_R) { if (!event.isAutoRepeat) reloadPage() }
        else if (key === Qt.Key_Space) { if (!event.isAutoRepeat) confirm() }
        else return
        event.accepted = true
    }

    function load() {
        if (tab < 0) return
        if (reader.running) {
            reader.pending = true
            return
        }
        reader.pending = false
        reader.page = tab
        reader.command = ["/usr/bin/python3", "-I", Quickshell.env("HOME")
            + "/.config/omarchy/plugins/lidaning.besmart/stats.py", "--module", metrics.keys[tab]]
        reader.running = true
    }
    Component.onCompleted: {
        forceActiveFocus()
        load()
    }
    onTabChanged: {
        reviewId = 0
        result = null
        selection = 0
        message = ""
        if (search) search.clear()
        if (reader && reader.page !== -1) load()
    }
    Process {
        id: reader
        property int page: -1
        property bool pending: false
        onExited: if (pending) Qt.callLater(panel.load)
        stdout: StdioCollector {
            onStreamFinished: {
                if (reader.page !== panel.tab || reader.pending) return
                const index = panel.selection
                try { panel.result = JSON.parse(text) }
                catch (e) { panel.result = {error: "offline"} }
                panel.moveTo(index)
            }
        }
    }
    function openWeb(id) {
        let path = paths[tab]
        if (id && tab === 3) path += "/" + id
        Qt.openUrlExternally("http://127.0.0.1:5090/" + path)
        dismiss()
    }
    component Action: Rectangle {
        required property string label
        signal execute()
        height: 34
        width: caption.implicitWidth + 24
        radius: 8
        color: Commons.Util.alpha(Commons.Color.foreground, mouse.containsMouse ? 0.16 : 0.07)
        SmartText { id: caption; anchors.centerIn: parent; text: parent.label }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.execute()
        }
    }
    Item {
        anchors.fill: parent
        visible: !panel.reviewId
        SmartText {
            font.pixelSize: 23
            font.bold: true
            text: "BeSmart"
        }
        Row {
            anchors.right: parent.right
            spacing: 7
            Action { label: catalog.t("web"); onExecute: panel.openWeb(0) }
            Action { label: "×"; onExecute: panel.dismiss() }
        }
        Metrics {
            id: metrics
            y: 50
            width: parent.width
            height: 100
            strings: catalog
            stats: panel.stats
            selected: panel.tab
            onChoose: index => panel.changeTab(index)
        }
        TextField {
            id: search
            onTextChanged: panel.moveTo(0)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    panel.forceActiveFocus()
                    event.accepted = true
                }
            }
            y: 166
            width: parent.width - reload.width - 8
            height: 34
            leftPadding: 12
            color: Commons.Color.foreground
            placeholderTextColor: Commons.Util.alpha(color, 0.6)
            placeholderText: catalog.t("filter")
            font.family: Commons.Style.font.family
            font.pixelSize: 13
            background: Rectangle {
                radius: 8
                color: Commons.Util.alpha(Commons.Color.foreground, 0.06)
                border.color: search.activeFocus ? Commons.Color.accent : "transparent"
            }
        }
        Action {
            id: reload
            anchors.right: parent.right
            y: search.y
            label: catalog.t("reload")
            onExecute: { panel.forceActiveFocus(); panel.reloadPage() }
        }
        SmartText {
            anchors.centerIn: parent
            visible: !list.count
            text: catalog.t(!panel.result ? "loading" : panel.result.error ?? "noItems")
        }
        ListView {
            id: list
            y: 214
            width: parent.width
            height: parent.height - y - 32
            clip: true
            ScrollBar.vertical: ScrollBar {}
            model: panel.filtered
            currentIndex: panel.current ? panel.selection : -1
            highlightMoveDuration: 0
            delegate: Rectangle {
                id: entry
                required property var modelData
                required property int index
                readonly property bool selected: panel.selection === index
                border.color: selected ? metrics.colors[panel.tab] ?? Commons.Color.accent : "transparent"
                width: list.width - 10
                height: 52
                radius: 8
                color: selected ? Commons.Util.alpha(metrics.colors[panel.tab] ?? Commons.Color.accent, 0.16)
                    : Commons.Util.alpha(Commons.Color.foreground, pointer.containsMouse ? 0.11 : 0.045)
                Rectangle {
                    x: 12; y: 20
                    width: 10; height: 10; radius: 5
                    color: metrics.colors[panel.tab] ?? Commons.Color.accent
                }
                SmartText {
                    x: 34; y: 7
                    width: parent.width - 70
                    font.pixelSize: 14
                    font.bold: true
                    font.strikeout: entry.modelData.done
                    text: entry.modelData.title
                }
                SmartText {
                    x: 34; y: 29
                    width: parent.width - 70
                    opacity: 0.72
                    text: entry.modelData.meta
                }
                SmartText { anchors.right: parent.right; anchors.rightMargin: 14; y: 15; text: panel.tab === 2 ? "›" : panel.tab === 3 ? "↗" : entry.modelData.done ? "✓" : "○" }
                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        panel.forceActiveFocus()
                        panel.moveTo(entry.index)
                        if (panel.tab >= 2) panel.confirm()
                    }
                }
            }
        }
        SmartText {
            anchors.bottom: parent.bottom
            width: parent.width - position.width - 12
            opacity: 0.85
            text: panel.saving ? catalog.t("saving") : panel.message || catalog.t(search.activeFocus
                ? "searchHelp" : panel.tab < 2 ? "finishHelp" : "openHelp")
        }
        SmartText {
            id: position
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: catalog.t("progress").arg(Commons.I18n.formatNumber(panel.current ? panel.selection + 1 : 0))
                .arg(Commons.I18n.formatNumber(panel.filtered.length))
        }
    }
    Loader {
        id: detail
        active: panel.reviewId > 0
        focus: active
        anchors.fill: parent
        sourceComponent: Review {
            recordId: panel.reviewId
            saving: panel.saving
            strings: catalog
            onBack: panel.backToList()
            onGrade: rating => panel.rate(panel.reviewId, rating)
        }
    }
}
