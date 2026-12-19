import QtQuick
import qs.Commons as Commons

Text {
    textFormat: Text.PlainText
    font.family: Commons.Style.font.family
    font.pixelSize: 12
    color: Commons.Color.foreground
    elide: Text.ElideRight
}
