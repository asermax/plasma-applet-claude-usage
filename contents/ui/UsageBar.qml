import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: bar

    property string title
    property real used: 0
    property string resetsIn
    property color progressColor: Kirigami.Theme.highlightColor

    Layout.fillWidth: true
    Layout.leftMargin: Kirigami.Units.smallSpacing
    Layout.rightMargin: Kirigami.Units.smallSpacing
    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents.Label {
        text: bar.title
        font.pixelSize: Kirigami.Units.gridUnit * 0.9
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Kirigami.Units.gridUnit * 0.4
            radius: height / 2
            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * (Math.min(Math.max(bar.used, 0), 100) / 100)
                radius: parent.radius
                color: bar.progressColor
            }
        }

        PlasmaComponents.Label {
            text: Math.round(bar.used) + "%"
            font.bold: true
            Layout.minimumWidth: Kirigami.Units.gridUnit * 2
            horizontalAlignment: Text.AlignRight
        }
    }

    PlasmaComponents.Label {
        text: bar.resetsIn
        font.pixelSize: Kirigami.Units.gridUnit * 0.8
        color: Kirigami.Theme.disabledTextColor
    }
}
