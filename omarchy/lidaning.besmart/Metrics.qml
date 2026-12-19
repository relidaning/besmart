pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons

Grid {
    id: group
    required property var stats
    required property var strings
    property int selected: -1
    signal choose(int index)
    readonly property var keys: ["checkins", "todos", "reviews", "studyplans"]
    readonly property var colors: ["#ff806b", "#3987e5", "#a854f7", "#fabf40"]
    readonly property var values: stats?.checkins ? [
        strings.t("progress").arg(n(stats.checkins.today_completed)).arg(n(stats.checkins.today_total)),
        n(stats.todos.active), n(stats.reviews.due_today), n(stats.studyplans.active)
    ] : ["–", "–", "–", "–"]
    readonly property var hints: stats?.checkins ? [
        strings.t("days").arg(n(stats.checkins.streak)) + " · " + strings.t("pts").arg(n(stats.checkins.score_today)),
        stats.todos.overdue ? strings.t("late").arg(n(stats.todos.overdue)) : strings.t("priority").arg(n(stats.todos.high_priority)),
        strings.t("courses").arg(n(stats.reviews.total_courses)),
        strings.t("completed").arg(n(stats.studyplans.completed))
    ] : []
    function n(v) { return Commons.I18n.formatNumber(v) }
    columns: width >= 470 || (height < 85 && width >= 300) ? 4 : 2
    spacing: width < 220 ? 3 : 6
    Repeater {
        model: 4
        Rectangle {
            id: cell
            required property int index
            readonly property color tint: group.colors[index]
            readonly property bool small: height < 48
            readonly property bool tiny: width < 96
            readonly property bool hint: height >= 76 && width >= 98
            width: (group.width - group.spacing * (group.columns - 1)) / group.columns
            height: (group.height - (group.columns === 2 ? group.spacing : 0)) / (4 / group.columns)
            radius: Math.min(11, height / 4)
            color: Commons.Util.alpha(tint, hover.containsMouse || group.selected === index ? 0.29 : 0.135)
            border.color: Commons.Util.alpha(tint, group.selected === index ? 1 : 0.25)
            Behavior on color { ColorAnimation { duration: Commons.Style.duration(120) } }
            Accessible.name: group.strings.t(group.keys[index]) + " " + value.text
            Accessible.role: Accessible.Button
            Accessible.onPressAction: group.choose(index)
            SmartText {
                id: name
                x: cell.tiny ? 4 : 10
                width: cell.small ? value.x - x - 2 : parent.width - 2*x
                y: cell.small ? (parent.height - height)/2 : Math.max(3, (parent.height - value.height - height - (cell.hint ? 21 : 6))/2)
                font.pixelSize: cell.tiny ? 9 : 12
                font.bold: true
                text: group.strings.t(cell.small && cell.tiny ? "short_" + group.keys[cell.index] : group.keys[cell.index])
            }
            SmartText {
                id: value
                x: cell.small ? parent.width - width - 4 : name.x
                y: cell.small ? (parent.height-height)/2 : name.y + name.height + 2
                color: Qt.tint(cell.tint, Commons.Util.alpha(Commons.Color.foreground, 0.28))
                font.bold: true
                font.pixelSize: cell.small ? (cell.tiny ? 9 : 12) : Math.min(cell.tiny ? 14 : 24, Math.floor(cell.height/3), Math.floor((parent.width - 16) / Math.max(1, text.length * 0.65)))
                text: group.values[cell.index]
            }
            SmartText {
                visible: cell.hint
                x: name.x
                y: value.y + value.height + 2
                width: parent.width - 2*x
                font.pixelSize: 10
                opacity: 0.82
                text: group.hints[cell.index] ?? ""
            }
            MouseArea {
                id: hover
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: group.choose(cell.index)
            }
        }
    }
}
