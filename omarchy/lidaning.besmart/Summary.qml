pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons

Item {
    id: view
    required property var stats
    property bool details: false
    signal pressed()
    clip: true
    Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
    readonly property bool ready: !!stats && !stats.error
    readonly property int header: details ? 52 : 32
    readonly property bool wide: width >= 430 && height >= 182
    readonly property bool chart: details && wide && height >= 362
    readonly property int growthHeight: !stats?.growth?.length || width < 476 ? 0
        : details ? (height >= 480 ? 105 : 0) : (height >= 220 ? 38 : 0)
    readonly property int bodyHeight: height - header - (chart ? 151 : 12) - growthHeight
    readonly property var today: stats?.checkins
    readonly property color gold: "#fabf40"
    function n(value) { return Commons.I18n.formatNumber(value) }
    readonly property var rows: {
        if (!ready) return []
        const c = stats.checkins, t = stats.todos, r = stats.reviews, p = stats.studyplans
        const urgency = t.overdue ? strings.t("overdue").arg(n(t.overdue)).arg(n(t.high_priority))
                                  : strings.t("priority").arg(n(t.high_priority))
        const items = [
            ["checkins", strings.t("progress").arg(n(c.today_completed)).arg(n(c.today_total)), "", "#ff806b", strings.t("progress").arg(n(c.today_completed)).arg(n(c.today_total))],
            ["todos", strings.t("active").arg(n(t.active)),
                details ? strings.t("tasks").arg(urgency).arg(n(t.completed)) : urgency,
                t.overdue ? "#e66666" : "#3987e5", n(t.active)],
            ["reviews", strings.t("due").arg(n(r.due_today)), strings.t("courses").arg(n(r.total_courses)), "#a854f7", n(r.due_today)],
            ["studyplans", strings.t("active").arg(n(p.active)),
                details ? strings.t("plans").arg(n(p.completed)).arg(n(p.total))
                        : strings.t("completed").arg(n(p.completed)), gold, n(p.active)]
        ]
        return wide ? items.slice(1) : items.slice(0, Math.max(1, Math.floor(bodyHeight / 21)))
    }
    component Label: Text {
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: view.details ? 16 : 12
        elide: Text.ElideRight
    }

    Accessible.role: Accessible.Button
    Accessible.name: strings.t(details ? "close" : "open")
    Accessible.onPressAction: pressed()
    MouseArea {
        id: action
        anchors.fill: parent
        anchors.leftMargin: view.details ? parent.width - 48 : 0
        anchors.bottomMargin: view.details ? parent.height - view.header : 0
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: view.pressed()
    }
    Label {
        x: view.details ? 10 : 28
        height: view.header
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: view.details ? 23 : 13
        font.bold: true
        text: "BeSmart"
    }
    Label {
        anchors.right: parent.right
        width: 44
        height: view.header
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: action.containsMouse ? Commons.Color.accent : Commons.Color.foreground
        font.pixelSize: view.details ? 24 : 16
        text: view.details ? "×" : "↗"
    }
    Label {
        visible: !view.ready
        x: 10
        y: view.header
        width: parent.width - 20
        height: Math.max(0, parent.height - y - 10)
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: {
            const error = view.stats?.error ?? "loading"
            const title = strings.t(error)
            if (!view.details || error === "loading") return title
            return title + "\n\n" + (error === "login" ? strings.t("instructions")
                + "\npython3 ~/.config/omarchy/plugins/lidaning.besmart/stats.py --login" : strings.t("retry"))
        }
    }
    component Panel: Rectangle {
        radius: 12
        color: Commons.Util.alpha(Commons.Color.foreground, action.containsMouse ? 0.085 : 0.045)
        Behavior on color { ColorAnimation { duration: Commons.Style.duration(120) } }
    }
    component Caption: Label {
        font.pixelSize: view.details ? 13 : 11
        opacity: 0.77
    }
    Panel {
        id: daily
        visible: view.ready && view.wide
        x: 10
        y: view.header
        width: Math.floor(view.width * 0.41)
        height: view.bodyHeight
        Label {
            x: 12
            y: 9
            font.bold: true
            text: strings.t("today")
        }
        Caption {
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 10
            text: {
                const c = view.today
                if (!c?.today_total) return strings.t("empty")
                const left = c.today_total - c.today_completed
                return left > 0 ? strings.t("left").arg(view.n(left)) : strings.t("done")
            }
        }
        Item {
            id: ring
            x: 9
            width: Math.min(parent.width * 0.45, parent.height - 44, 126)
            height: width
            y: (parent.height - height + 24) / 2
            readonly property real fraction: view.today?.today_total
                ? Math.min(1, view.today.today_completed / view.today.today_total) : 0
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: Math.round(width * 0.09)
                border.color: Commons.Util.alpha(Commons.Color.foreground, 0.13)
            }
            Canvas {
                anchors.fill: parent
                property real progress: ring.fraction
                Behavior on progress { NumberAnimation { duration: Commons.Style.duration(320); easing.type: Easing.OutCubic } }
                onProgressChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    if (!progress) return
                    ctx.lineWidth = Math.round(width * 0.09)
                    ctx.lineCap = "round"
                    ctx.strokeStyle = view.gold
                    ctx.beginPath()
                    ctx.arc(width / 2, height / 2, (width - ctx.lineWidth) / 2,
                            -Math.PI / 2, Math.PI * (2 * progress - 0.5))
                    ctx.stroke()
                }
            }
            Label {
                anchors.centerIn: parent
                text: strings.t("percent").arg(view.n(Math.round(ring.fraction * 100)))
                font.pixelSize: Math.round(parent.width * 0.21)
                font.bold: true
            }
        }
        Column {
            x: ring.x + ring.width + 12
            anchors.verticalCenter: ring.verticalCenter
            spacing: Math.max(0, Math.min(10, (daily.height - 140) / 3))
            Repeater {
                model: view.today && view.wide ? [
                    ["checkins", strings.t("progress").arg(view.n(view.today.today_completed)).arg(view.n(view.today.today_total))],
                    ["streak", strings.t("days").arg(view.n(view.today.streak))],
                    ["points", view.n(view.today.score_today)]
                ] : []
                Column {
                    required property var modelData
                    Caption { text: strings.t(parent.modelData[0]) }
                    Label { text: parent.modelData[1]; font.bold: true }
                }
            }
        }
    }
    Column {
        id: modules
        x: view.wide ? daily.x + daily.width + 9 : 9
        y: view.header
        width: view.width - x - 12
        spacing: view.wide ? 5 : 2
        Repeater {
            model: view.rows
            Panel {
                id: row
                required property var modelData
                width: modules.width
                height: Math.floor((view.bodyHeight + modules.spacing) / Math.max(1, view.rows.length)) - modules.spacing
                radius: 8
                readonly property bool subtitle: height >= 40 && !!modelData[2] && width > 205
                Rectangle {
                    x: 9
                    anchors.verticalCenter: name.verticalCenter
                    width: 8
                    height: 8
                    radius: 4
                    color: row.modelData[3]
                }
                Label {
                    id: name
                    x: 24
                    width: Math.max(0, count.x - x - 5)
                    y: (parent.height - height - (row.subtitle ? sub.height + 3 : 0)) / 2
                    font.bold: true
                    font.pixelSize: row.width < 180 ? 10 : view.details ? 16 : 13
                    text: strings.t(row.modelData[0])
                }
                Label {
                    id: count
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: name.verticalCenter
                    font.pixelSize: name.font.pixelSize
                    text: row.width < 200 ? row.modelData[4] : row.modelData[1]
                }
                Caption {
                    id: sub
                    visible: row.subtitle
                    x: name.x
                    width: row.width - x - 5
                    y: name.y + name.height + 3
                    text: row.modelData[2]
                }
            }
        }
    }
    Item {
        visible: view.growthHeight > 0
        x: 15
        y: view.header + view.bodyHeight + 8
        width: view.width - 30
        height: view.growthHeight
        Label {
            visible: view.details
            text: strings.t("growth")
            font.bold: true
            y: 5
        }
        Row {
            y: view.details ? 36 : 0
            width: parent.width
            spacing: 14
            Repeater {
                model: view.growthHeight ? view.stats?.growth ?? [] : []
                Item {
                    id: meter
                    required property var modelData
                    readonly property color tint: ({wisdom: "#a854f7", health: "#1fa874",
                        capability: "#3987e5", wealth: view.gold})[modelData.attribute]
                    width: (parent.width - 42) / 4
                    height: view.details ? 60 : 26
                    Caption {
                        text: strings.t(meter.modelData.attribute)
                        font.pixelSize: view.details ? 13 : 10
                        opacity: 1
                    }
                    Caption {
                        anchors.right: parent.right
                        text: strings.t("level").arg(view.n(meter.modelData.level))
                        font.pixelSize: view.details ? 13 : 10
                        font.bold: true
                    }
                    Rectangle {
                        y: view.details ? 23 : 18
                        width: parent.width
                        height: view.details ? 6 : 4
                        radius: 3
                        color: Commons.Util.alpha(meter.tint, 0.2)
                        Rectangle {
                            height: parent.height
                            radius: 3
                            color: meter.tint
                            width: parent.width * meter.modelData.progress
                            Behavior on width { NumberAnimation { duration: Commons.Style.duration(180) } }
                        }
                    }
                    Caption {
                        visible: view.details
                        y: 38
                        font.pixelSize: 11
                        text: strings.t("xp").arg(view.n(meter.modelData.xp)).arg(view.n(meter.modelData.left))
                    }
                }
            }
        }
    }
    Scores {
        visible: view.ready && view.chart
        x: 10
        y: view.header + view.bodyHeight + view.growthHeight + 10
        width: view.width - 20
        height: 130
        days: visible ? view.stats?.history ?? [] : []
        strings: strings
    }
}
