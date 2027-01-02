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
    signal createEntry(int page, var form)
    function newEntry() {
        if (![0, 1].includes(tab) || saving) return
        clearMessage.stop()
        message = ""
        editor.active = true
    }
    function closeEditor() {
        editor.active = false
        message = ""
        forceActiveFocus()
    }
    signal rate(double ident, string rating)
    signal completePlanTask(double taskId)
    property double planId: 0
    property double reviewId: 0
    function backToList() {
        planId = 0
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
        return (result?.items ?? []).filter(item => (item.title + " " + (item.content ?? "") + " " + item.meta).toLowerCase().includes(query))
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
            planId = current.id
        } else if (!current.done) {
            message = ""
            complete(tab, current.id)
        }
    }
    function finished(page, response, ident) {
        if (ident === 0 && (page === 0 || page === 1)) {
            if (response.success) {
                if (editor.active && tab === page) {
                    closeEditor()
                    if (page === 1) search.clear()
                }
                if (page === 1 && tab === 1) load()
                message = catalog.t(page === 0 ? "diarySaved" : "created")
            } else {
                message = catalog.t(response.error === "login" ? "login" : page === 0 ? "diaryFailed" : "createFailed")
            }
            clearMessage.restart()
            return
        }
        if (page === 3 && planId === ident) {
            planDetail.item?.finished(response)
            return
        }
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
        if (editor.active) {
            if (event.key === Qt.Key_Escape && !saving) closeEditor()
            else return
            event.accepted = true
            return
        }
        if (reviewId || planId || search.activeFocus) return
        const key = event.key
        const mods = event.modifiers
        const gg = prefix.running && key === Qt.Key_G
        prefix.stop()
        if (mods === Qt.ControlModifier && (key === Qt.Key_D || key === Qt.Key_U)) {
            moveTo(selection + (key === Qt.Key_D ? 1 : -1) * Math.max(1, Math.floor(list.height / 112)))
        } else if (mods === Qt.ShiftModifier && key === Qt.Key_G) {
            moveTo(filtered.length - 1)
        } else if (mods !== Qt.NoModifier) return
        else if ((key === Qt.Key_D && tab === 0) || (key === Qt.Key_A && tab === 1)) newEntry()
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
        if (editor?.active) closeEditor()
        planId = 0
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
        visible: !panel.planId && !panel.reviewId && !editor.active
        SmartText {
            font.pixelSize: 23
            font.bold: true
            text: "BeSmart"
        }
        Row {
            anchors.right: parent.right
            spacing: 7
            Action { visible: panel.tab === 0; label: catalog.t("diary"); onExecute: panel.newEntry() }
            Action { visible: panel.tab === 1; label: catalog.t("newTodo"); onExecute: panel.newEntry() }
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
                height: modelData.content ? 72 : 52
                radius: 8
                color: selected ? Commons.Util.alpha(metrics.colors[panel.tab] ?? Commons.Color.accent, 0.16)
                    : Commons.Util.alpha(Commons.Color.foreground, pointer.containsMouse ? 0.11 : 0.045)
                Rectangle {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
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
                    visible: !!entry.modelData.content
                    text: entry.modelData.content ?? ""
                    opacity: 0.92
                }
                SmartText {
                    x: 34; y: parent.height - 23
                    width: parent.width - 70
                    opacity: 0.72
                    text: entry.modelData.meta
                }
                SmartText { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: panel.tab >= 2 ? "›" : entry.modelData.done ? "✓" : "○" }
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
        id: editor
        anchors.fill: parent
        active: false
        focus: active
        onLoaded: item.start()
        sourceComponent: Column {
            id: form
            spacing: 12
            enabled: !panel.saving
            Shortcut {
                sequences: ["Ctrl+Return", "Ctrl+Enter"]
                enabled: editor.active && !panel.saving
                onActivated: form.submit()
            }
            readonly property bool diary: panel.tab === 0
            readonly property bool historyChanged: diary && savedText !== ""
                && description.text !== savedText && !description.text.startsWith(savedText + "\n")
            readonly property string addition: diary && !historyChanged
                ? description.text.slice(savedText.length + (savedText ? 1 : 0)) : ""
            readonly property int lengthUsed: addition.length
            readonly property bool canAppend: !historyStatus && !!addition.trim() && lengthUsed <= 4000
            property string savedText: ""
            property string historyStatus: diary ? catalog.t("loading") : ""
            Process {
                id: historyReader
                command: ["/usr/bin/python3", "-I", Quickshell.env("HOME")
                    + "/.config/omarchy/plugins/lidaning.besmart/stats.py", "--today-diary"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        let result
                        try { result = JSON.parse(text) } catch (e) { result = {} }
                        if (typeof result?.text === "string") {
                            form.savedText = result.text
                            description.text = result.text ? result.text + "\n" : ""
                            description.cursorPosition = description.length
                            form.historyStatus = ""
                        } else {
                            form.historyStatus = catalog.t(result?.error === "login" ? "login" : "diaryReadFailed")
                        }
                    }
                }
            }
            function start() {
                if (diary) historyReader.running = true
                const field = diary ? description : title
                field.forceActiveFocus()
            }
            function submit() {
                if (panel.saving) return
                if (diary) {
                    if (canAppend) panel.createEntry(0, {text: addition})
                    return
                }
                if (!title.text.trim()) {
                    title.forceActiveFocus()
                    return
                }
                const date = due.text.trim()
                if (date) {
                    const parsed = new Date(date + "T00:00:00Z")
                    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || date.startsWith("0000")
                            || isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== date) {
                        panel.message = catalog.t("invalidDate")
                        due.forceActiveFocus()
                        return
                    }
                }
                panel.message = ""
                panel.createEntry(1, {title: title.text, description: description.text,
                    priority: priority.value, due_date: date})
            }
            component Field: TextField {
                height: 38
                color: Commons.Color.foreground
                font.family: Commons.Style.font.family
                placeholderTextColor: Commons.Util.alpha(color, 0.6)
                background: Rectangle {
                    radius: 8
                    color: Commons.Util.alpha(Commons.Color.foreground, 0.07)
                    border.color: parent.activeFocus ? Commons.Color.accent : "transparent"
                }
            }
            SmartText { visible: !form.diary; text: catalog.t("todoTitle"); font.pixelSize: 16 }
            Field { visible: !form.diary; id: title; KeyNavigation.backtab: cancelButton; KeyNavigation.tab: description; width: parent.width; onAccepted: form.submit() }
            SmartText { text: catalog.t(form.diary ? "todayDiary" : "description") }
            ScrollView {
                width: parent.width
                height: form.diary ? Math.max(60, form.height - 140) : Math.max(60, Math.min(180, form.height - 370))
                TextArea {
                    id: description
                    textFormat: TextEdit.PlainText
                    readOnly: form.diary && !!form.historyStatus
                    placeholderText: form.historyStatus
                    KeyNavigation.priority: KeyNavigation.BeforeItem
                    KeyNavigation.tab: form.diary ? (createButton.enabled ? createButton : cancelButton) : priority
                    KeyNavigation.backtab: form.diary ? cancelButton : title
                    wrapMode: TextEdit.Wrap
                    color: Commons.Color.foreground
                    font.family: Commons.Style.font.family
                    background: Rectangle {
                        radius: 8
                        color: Commons.Util.alpha(Commons.Color.foreground, 0.07)
                        border.color: description.activeFocus ? Commons.Color.accent : "transparent"
                    }
                }
            }
            SmartText { visible: !form.diary; text: catalog.t("todoPriority") }
            Row {
                id: priority
                visible: !form.diary
                readonly property var options: ["low", "medium", "high"]
                property int choice: 1
                readonly property string value: options[choice]
                KeyNavigation.tab: due
                KeyNavigation.backtab: description
                Keys.onPressed: event => {
                    if (event.modifiers !== Qt.NoModifier) return
                    if (event.key === Qt.Key_H) choice = (choice + options.length - 1) % options.length
                    else if (event.key === Qt.Key_L) choice = (choice + 1) % options.length
                    else return
                    event.accepted = true
                }
                spacing: 8
                Repeater {
                    model: priority.options
                    Action {
                        required property string modelData
                        required property int index
                        label: catalog.t(modelData)
                        border.width: priority.activeFocus ? 3 : 1
                        border.color: priority.value === modelData ? Commons.Color.accent : "transparent"
                        onExecute: { priority.choice = index; priority.forceActiveFocus() }
                    }
                }
            }
            SmartText { visible: !form.diary; text: catalog.t("due") }
            Field { visible: !form.diary; id: due; KeyNavigation.backtab: priority; KeyNavigation.tab: createButton.enabled ? createButton : cancelButton; width: parent.width; placeholderText: "YYYY-MM-DD"; onAccepted: form.submit() }
            component FormButton: Action {
                border.color: activeFocus ? Commons.Color.accent : "transparent"
                border.width: 2
                Keys.onReturnPressed: execute()
                Keys.onEnterPressed: execute()
                Keys.onSpacePressed: execute()
            }
            Row {
                spacing: 8
                FormButton {
                    id: createButton
                    KeyNavigation.tab: cancelButton
                    KeyNavigation.backtab: form.diary ? description : due
                    label: catalog.t(form.diary ? "addDiary" : "createTodo")
                    enabled: form.diary ? form.canAppend : !!title.text.trim()
                    opacity: enabled ? 1 : 0.45
                    onExecute: form.submit()
                }
                FormButton {
                    id: cancelButton
                    KeyNavigation.tab: form.diary ? description : title
                    KeyNavigation.backtab: createButton.enabled ? createButton : form.diary ? description : due
                    label: catalog.t("cancelTodo")
                    onExecute: panel.closeEditor()
                }
            }
            SmartText { width: parent.width; text: panel.saving ? catalog.t("saving") : panel.message || (form.diary ? (form.historyChanged ? catalog.t("diaryAppendOnly") : catalog.t("diaryHelp").arg(form.lengthUsed)) : catalog.t("todoHelp")) }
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
    Loader {
        id: planDetail
        active: panel.planId > 0
        focus: active
        anchors.fill: parent
        sourceComponent: Plan {
            recordId: panel.planId
            saving: panel.saving
            onCompleteTask: taskId => panel.completePlanTask(taskId)
            strings: catalog
            onBack: panel.backToList()
            onWeb: panel.openWeb(panel.planId)
        }
    }
}
