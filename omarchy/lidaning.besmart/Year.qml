pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons

Rectangle {
    id: year
    required property var days
    required property var strings
    color: Commons.Util.alpha(Commons.Color.foreground, 0.055)
    radius: 11
    SmartText {
        x: 10; y: 6
        font.bold: true
        text: year.strings.t("year")
    }
    SmartText {
        anchors.right: parent.right
        anchors.rightMargin: 10
        y: 7
        opacity: 0.8
        font.pixelSize: 10
        text: year.days.length ? year.strings.t("totalXp").arg(Commons.I18n.formatNumber(year.days.reduce((a,b) => a+b,0))) : "–"
    }
    Canvas {
        id: heat
        x: 9; y: 28
        width: parent.width - 18
        height: parent.height - 36
        property var values: year.days
        property color empty: Commons.Util.alpha(Commons.Color.foreground, 0.1)
        onValuesChanged: requestPaint()
        onEmptyChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0,0,width,height)
            const sorted = values.filter(v => v > 0).sort((a,b) => a-b)
            const q = p => sorted[Math.floor((sorted.length - 1) * p)]
            const w = width/53, h = height/7
            values.forEach((v,i) => {
                ctx.fillStyle = !v ? empty : v <= q(.25) ? "#6b4608" : v <= q(.5) ? "#a86f06" : v <= q(.75) ? "#f0a91c" : "#fbcf5c"
                ctx.fillRect(Math.floor(i/7)*w, (i%7)*h, w-1.5, h-1.5)
            })
        }
    }
}
