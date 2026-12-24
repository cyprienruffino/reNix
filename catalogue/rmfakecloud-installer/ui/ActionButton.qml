import QtQuick

Rectangle {
    id: button
    property alias text: label.text
    signal clicked()

    width: Math.max(label.implicitWidth + 80, 560)
    height: 100
    radius: 12
    border.width: 4
    border.color: enabled ? "black" : "#aaaaaa"
    color: area.pressed ? "#dddddd" : "white"

    Text {
        id: label
        anchors.centerIn: parent
        font.pixelSize: 34
        color: button.enabled ? "black" : "#aaaaaa"
    }

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: button.enabled
        onClicked: button.clicked()
    }
}
