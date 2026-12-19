pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Commons as Commons

Item {
    id: tile
    clip: true
    property var handler: null
    readonly property var stats: handler ? JSON.parse(handler.preview()) : null
    readonly property var display: QsWindow.window?.screen
    readonly property bool ready: !!stats?.checkins
    Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
    function open() { if (display && handler) handler.open(display.name) }
    Timer {
        running: tile.visible
        triggeredOnStart: true
        repeat: true
        interval: tile.handler ? 60000 : 1500
        onTriggered: {
            tile.handler = Commons.IpcRegistry.handlerFor("dotfiles.besmart")
            tile.handler?.refresh()
        }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.open()
    }
    SmartText {
        x: 28
        height: 32
        verticalAlignment: Text.AlignVCenter
        font.bold: true
        font.pixelSize: 13
        text: "BeSmart"
    }
    SmartText {
        anchors.right: parent.right
        anchors.rightMargin: 14
        height: 32
        verticalAlignment: Text.AlignVCenter
        opacity: 0.75
        text: tile.width > 230 && tile.stats?.date
            ? Qt.locale(Commons.I18n.formatLocale).toString(new Date(tile.stats.date + "T12:00:00"), "ddd, MMM d") : "↗"
    }
    SmartText {
        visible: !tile.ready
        y: 32; width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: strings.t(tile.stats?.error ?? "loading")
    }
    Loader {
        active: tile.ready
        x: 8; y: 32
        width: tile.width - 16
        height: tile.height - 43
        sourceComponent: Item {
            id: body
            readonly property bool side: width >= 444 && height >= 144
            readonly property bool stacked: !side && width >= 225 && height >= 290
            readonly property bool split: width >= 610 && height >= 275
            readonly property bool year: split || (width >= 295 && height >= (stacked ? 483 : 382))
            readonly property bool scores: width >= 235 && height >= (side ? 275 : stacked ? 392 : 191)
            readonly property int charts: year && !split ? 2 : scores ? 1 : 0
            readonly property int chartHeight: charts ? Math.floor((height - (stacked ? 290 : side ? 180 : 90)) / charts) : 0
            readonly property int meters: split && height >= 395 && tile.stats?.growth?.length ? 50 : 0
            readonly property int topHeight: height - charts*Math.min(138, chartHeight) - meters
            Metrics {
                y: 0
                width: body.side ? Math.min(300, body.width * 0.51) : body.width
                height: body.stacked ? 98 : body.topHeight
                stats: tile.stats
                strings: strings
                onChoose: index => { if (tile.handler && tile.display) tile.handler.modules(tile.display.name, index) }
            }
            Loader {
                active: body.side || body.stacked
                x: body.side ? Math.min(300, body.width * 0.51) + 8 : 0
                y: body.stacked ? 106 : 0
                width: body.width - x
                height: body.topHeight - y
                sourceComponent: Agenda { stats: tile.stats; strings: strings }
            }
            Row {
                x: 6
                y: body.topHeight + 10
                visible: body.meters > 0
                spacing: 16
                Repeater {
                    model: body.meters ? tile.stats.growth : []
                    Item {
                        id: attribute
                        required property var modelData
                        width: (body.width - 60)/4
                        height: 38
                        SmartText {
                            text: strings.t(attribute.modelData.attribute)
                        }
                        SmartText {
                            anchors.right: parent.right
                            text: strings.t("level").arg(Commons.I18n.formatNumber(attribute.modelData.level))
                            opacity: 0.8
                        }
                        Rectangle {
                            width: parent.width
                            height: 5
                            y: 23
                            radius: 3
                            color: Commons.Util.alpha(Commons.Color.foreground, 0.12)
                            Rectangle {
                                width: parent.width * attribute.modelData.progress
                                height: parent.height
                                radius: 3
                                color: ({wisdom:"#a854f7", health:"#1fa874", capability:"#3987e5", wealth:"#fabf40"})[attribute.modelData.attribute]
                            }
                        }
                    }
                }
            }
            Scores {
                visible: body.scores
                x: 0; y: body.topHeight + body.meters + 8
                width: body.split ? body.width * 0.43 : body.width
                height: Math.max(1, Math.min(138,body.chartHeight)-8)
                days: visible ? tile.stats?.history ?? [] : []
                strings: strings
            }
            Loader {
                active: body.year
                x: body.split ? body.width * 0.43 + 8 : 0
                y: body.topHeight + body.meters + (body.split ? 0 : Math.min(138,body.chartHeight)) + 8
                width: body.width - x
                height: body.height - y
                sourceComponent: Year { days: tile.stats?.year ?? []; strings: strings }
            }
        }
    }
}
