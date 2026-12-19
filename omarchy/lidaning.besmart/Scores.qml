pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons

Rectangle {
    id: scores
    required property var days
    required property var strings
    readonly property real peak: Math.max(1, ...days.map(d => d.score ?? 0))
    color: Commons.Util.alpha(Commons.Color.foreground, 0.055)
    radius: 11
    SmartText {
        x: 10; y: 6
        font.bold: true
        text: scores.strings.t("scores")
    }
    SmartText {
        anchors.right: parent.right
        anchors.rightMargin: 10
        y: 7
        opacity: 0.8
        font.pixelSize: 10
        text: scores.days.length ? scores.strings.t("period").arg(Commons.I18n.formatNumber(scores.days.reduce((sum, d) => sum + d.score, 0))) : scores.strings.t("missing")
    }
    Row {
        x: 6; y: 26
        Repeater {
            model: scores.days
            Item {
                id: bar
                required property var modelData
                width: (scores.width - 12) / 14
                height: scores.height - 30
                Rectangle {
                    y: 14
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(24, parent.width * 0.56)
                    height: Math.max(1, parent.height - 29)
                    radius: 3
                    color: Commons.Util.alpha(Commons.Color.foreground, 0.09)
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: bar.modelData.score > 0 ? Math.max(2, parent.height * bar.modelData.score / scores.peak) : 0
                        radius: 3
                        color: "#fabf40"
                    }
                }
                SmartText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: 10
                    text: bar.modelData.score === null ? "–" : bar.modelData.score ? Commons.I18n.formatNumber(bar.modelData.score) : ""
                }
                SmartText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    opacity: 0.75
                    font.pixelSize: 10
                    text: Commons.I18n.formatNumber(bar.modelData.day)
                }
            }
        }
    }
}
