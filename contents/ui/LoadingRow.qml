import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

RowLayout {
    id: loadingRow

    property string message

    Layout.fillWidth: true
    Layout.leftMargin: Kirigami.Units.smallSpacing
    Layout.rightMargin: Kirigami.Units.smallSpacing
    Layout.topMargin: Kirigami.Units.smallSpacing
    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents.BusyIndicator {
        running: loadingRow.visible
        implicitWidth: Kirigami.Units.gridUnit
        implicitHeight: Kirigami.Units.gridUnit
    }

    PlasmaComponents.Label {
        text: loadingRow.message
        font.pixelSize: Kirigami.Units.gridUnit * 0.8
        color: Kirigami.Theme.disabledTextColor
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
    }
}
