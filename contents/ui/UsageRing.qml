import QtQuick
import QtQuick.Shapes
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: ring

    property string letter
    property real used: 0
    property color progressColor: Kirigami.Theme.highlightColor
    property bool hasData: false
    property bool hasError: false

    readonly property real strokeWidth: width * 0.15
    readonly property real arcRadius: (width - strokeWidth) / 2
    readonly property real sweepAngle: hasError ? 360 : hasData ? Math.min(Math.max(used, 0), 100) / 100 * 360 : 0
    readonly property color arcColor: hasError
        ? Kirigami.Theme.negativeTextColor
        : hasData ? progressColor : Kirigami.Theme.disabledTextColor

    // CurveRenderer antialiases on its own. A multisampled layer did the same before, but its
    // texture kept the size of its first frame, which clipped rings that were laid out later.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)
            strokeWidth: ring.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.arcRadius
                radiusY: ring.arcRadius
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.arcColor
            strokeWidth: ring.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.arcRadius
                radiusY: ring.arcRadius
                startAngle: -90
                sweepAngle: ring.sweepAngle
            }
        }
    }

    PlasmaComponents.Label {
        anchors.centerIn: parent
        text: ring.letter
        font.pixelSize: ring.width * 0.45
        font.bold: true
        color: "white"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
