pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons

Rectangle {
    id: agenda
    required property var stats
    required property var strings
    readonly property string today: stats?.date ?? ""
    readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
    readonly property date now: new Date(today + "T12:00:00")
    readonly property int offset: (new Date(now.getFullYear(), now.getMonth(), 1).getDay() + 6) % 7
    readonly property int length: new Date(now.getFullYear(), now.getMonth()+1, 0).getDate()
    readonly property bool side: width >= 365
    readonly property bool month: width >= 181 && height >= (side ? 145 : 181)
    property string selected: ""
    onTodayChanged: selected = ""
    readonly property var events: (stats?.events ?? []).filter(e => selected ? e.date === selected : e.date >= today && !e.done)
    color: Commons.Util.alpha(Commons.Color.foreground, 0.055)
    radius: 11
    Item {
        id: calendar
        visible: agenda.month
        width: agenda.side ? Math.floor(agenda.width * 0.48) : parent.width
        height: agenda.side ? parent.height : Math.min(168, parent.height - 47)
        SmartText {
            x: 9
            y: 6
            font.bold: true
            text: agenda.locale.toString(agenda.now, "MMMM yyyy")
        }
        Grid {
            x: 5
            y: 25
            columns: 7
            Repeater {
                model: agenda.month ? (1 + Math.ceil((agenda.offset + agenda.length)/7)) * 7 : 0
                Item {
                    id: day
                    required property int index
                    readonly property int number: index - 6 - agenda.offset
                    readonly property string key: number > 0 && number <= agenda.length
                        ? agenda.today.slice(0,8) + String(number).padStart(2,"0") : ""
                    readonly property bool marked: key !== "" && key === (agenda.selected || agenda.today)
                    width: (calendar.width - 10) / 7
                    height: (calendar.height - 27) / (1 + Math.ceil((agenda.offset + agenda.length)/7))
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 2, 26)
                        height: parent.height
                        radius: 5
                        color: day.marked ? "#fabf40" : pointer.containsMouse ? Commons.Util.alpha(Commons.Color.foreground, 0.16) : "transparent"
                    }
                    SmartText {
                        anchors.centerIn: parent
                        font.pixelSize: Math.min(12, Math.floor(day.height * 0.65))
                        color: day.marked ? "#14171f" : Commons.Color.foreground
                        opacity: day.index < 7 ? 0.6 : 1
                        text: day.index < 7 ? agenda.locale.dayName((day.index+1)%7, Locale.NarrowFormat)
                            : day.key ? Commons.I18n.formatNumber(day.number) : ""
                    }
                    Rectangle {
                        visible: !!day.key && !!agenda.stats?.events?.some(e => e.date === day.key)
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: 3; height: 3; radius: 2
                        color: day.marked ? "#14171f" : "#fabf40"
                    }
                    MouseArea {
                        id: pointer
                        enabled: !!day.key
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: agenda.selected = agenda.selected === day.key ? "" : day.key
                    }
                }
            }
        }
    }
    Item {
        x: (agenda.side && agenda.month ? calendar.width : 0) + 9
        y: (agenda.month && !agenda.side ? calendar.height : 0) + 5
        width: parent.width - x - 8
        height: parent.height - y - 3
        SmartText {
            width: parent.width
            font.pixelSize: 11
            font.bold: true
            text: agenda.selected ? agenda.locale.toString(new Date(agenda.selected + "T12:00:00"), "ddd MMM d") : agenda.strings.t("upcoming")
        }
        SmartText {
            y: 18
            width: parent.width
            visible: !agenda.events.length
            opacity: 0.75
            font.pixelSize: 11
            text: agenda.strings.t(agenda.stats?.events ? "nothing" : "offline")
        }
        ListView {
            y: 17
            width: parent.width
            height: parent.height - y
            clip: true
            model: agenda.events
            delegate: SmartText {
                required property var modelData
                width: ListView.view.width
                height: agenda.side ? implicitHeight + 10 : 20
                wrapMode: agenda.side ? Text.Wrap : Text.NoWrap
                maximumLineCount: agenda.side ? 3 : 1
                font.pixelSize: 11
                font.strikeout: modelData.done
                text: (agenda.selected ? "" : agenda.locale.toString(new Date(modelData.date + "T12:00:00"), "MMM d") + "  ")
                    + (modelData.time ? modelData.time + "  " : "") + modelData.title
            }
        }
    }
}
