import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

// One provider's block in the popup, built from an entry of the services list in main.qml
ColumnLayout {
    id: section

    property var service
    property bool showSeparator: false

    Layout.fillWidth: true
    spacing: 0

    Kirigami.Separator {
        visible: section.showSeparator
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
    }

    PlasmaComponents.Label {
        text: section.service.title
        font.bold: true
        font.pixelSize: Kirigami.Units.gridUnit * 0.9
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    PlasmaComponents.Label {
        visible: section.service.error !== "" && !section.service.hasData
        text: section.service.error
        color: Kirigami.Theme.negativeTextColor
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.rightMargin: Kirigami.Units.smallSpacing
    }

    LoadingRow {
        visible: section.service.loading && !section.service.hasData && section.service.error === ""
        message: section.service.loadingMessage
    }

    Repeater {
        model: section.service.windows

        delegate: UsageBar {
            required property var modelData
            required property int index

            Layout.topMargin: index === 0 ? Kirigami.Units.smallSpacing : Kirigami.Units.largeSpacing
            title: modelData.label
            used: modelData.used
            resetsIn: modelData.resets_in
            progressColor: modelData.color
        }
    }

    Repeater {
        model: section.service.extras

        delegate: ColumnLayout {
            required property var modelData

            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: modelData.label
                font.pixelSize: Kirigami.Units.gridUnit * 0.9
            }

            PlasmaComponents.Label {
                text: modelData.value
                font.bold: true
                font.pixelSize: Kirigami.Units.gridUnit * 1.1
            }
        }
    }
}
