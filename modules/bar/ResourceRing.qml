import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Icono rodeado por un anillo de progreso, sin tarjeta de fondo
// ni shader: igual que los anillos de audio/micrófono.
Item {
    id: root

    property real value: 0
    property string label: ""
    property string iconName: ""
    property string iconSource: ""
    property color progressColor: Theme.m3Primary
    property bool showRing: true
    property bool wheelEnabled: false
    property bool tipVisible: false
    // Barra abajo: el globo abre hacia arriba, con la cola hacia abajo.
    property bool tipAbove: false
    // Barra vertical: el globo sale hacia el interior de la pantalla a la
    // altura del anillo (derecha si la barra está a la izquierda y viceversa).
    property bool vertical: false
    property bool barAtLeft: false

    // Unidad del globo de ayuda: los medidores de uso van en %, la
    // temperatura en grados.
    property string unit: "%"
    // Texto personalizado para el globo (p. ej. bajada y subida de red).
    property string customTipText: ""
    // Dato secundario opcional en la cabecera de la mini gráfica (p. ej. temp GPU).
    property string secondaryText: ""
    // Mini gráfica en el globo de ayuda: "line" (curva simple), "network"
    // (bajada/subida) o "disks" (barras por partición). Vacío = sólo texto.
    property string graphKind: ""
    property var graphSamples: null
    property int sampleColumn: -1
    property int rxColumn: 7
    property int txColumn: 8
    property var resources: null

    readonly property bool showGraphTip: ShellLayout.sensorTooltipGraphs
        && root.graphKind !== ""

    signal wheelUp()
    signal wheelDown()

    readonly property string tipText: root.customTipText !== ""
        ? root.customTipText
        : (root.label !== ""
            ? root.label + " " + Math.round(root.value) + root.unit
            : "")

    readonly property string resolvedIconSource: root.iconSource !== ""
        ? root.iconSource
        : (root.iconName !== ""
            ? IconResolver.source(root.iconName, "application-x-executable")
            : "")

    implicitWidth: 28
    implicitHeight: 28

    Shape {
        anchors.fill: parent
        visible: root.showRing
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 2
            strokeColor: Theme.hairline
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.width / 2 - 2
                radiusY: root.height / 2 - 2
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: 2
            strokeColor: root.progressColor
            fillColor: "transparent"
            capStyle: root.value > 0 ? ShapePath.RoundCap : ShapePath.FlatCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.width / 2 - 2
                radiusY: root.height / 2 - 2
                startAngle: -90
                sweepAngle: 360 * Math.max(0, Math.min(1, root.value / 100))
            }
        }
    }

    IconImage {
        anchors.centerIn: parent
        implicitSize: 15
        source: root.resolvedIconSource
        layer.enabled: true
        layer.effect: MultiEffect {
            // Tinte fijo: el interruptor de la barra no toca los anillos.
            colorization: 1.0
            colorizationColor: Theme.iconTint
        }
    }

    Timer {
        id: tipDelay
        interval: 1000
        repeat: false
        onTriggered: root.tipVisible = true
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: tipDelay.restart()
        onExited: {
            tipDelay.stop();
            root.tipVisible = false;
        }
        onWheel: function(wheel) {
            if (!root.wheelEnabled)
                return;
            if (wheel.angleDelta.y > 0)
                root.wheelUp();
            else if (wheel.angleDelta.y < 0)
                root.wheelDown();
        }
    }

    Loader {
        active: root.tipVisible && (root.tipText !== "" || root.showGraphTip)
        sourceComponent: PopupWindow {
            id: tip
            visible: true
            color: "transparent"
            grabFocus: false

            readonly property int bleed: 14
            readonly property int maxPoints: 36
            readonly property var diskList: root.resources && Array.isArray(root.resources.disks)
                ? root.resources.disks : []
            readonly property bool graphActive: root.showGraphTip
                && (root.graphKind !== "disks" || tip.diskList.length > 0)
            readonly property bool isLineGraph: tip.graphActive && root.graphKind === "line"
            readonly property bool isNetworkGraph: tip.graphActive && root.graphKind === "network"
            readonly property bool isDisksGraph: tip.graphActive && root.graphKind === "disks"

            readonly property var lineSeries: tip.isLineGraph
                ? tip.extractSeries(root.sampleColumn) : []
            readonly property var rxSeries: tip.isNetworkGraph
                ? tip.extractSeries(root.rxColumn) : []
            readonly property var txSeries: tip.isNetworkGraph
                ? tip.extractSeries(root.txColumn) : []

            readonly property real lineMin: root.unit === "°C" ? 20 : 0
            readonly property real lineMax: {
                if (root.unit !== "°C")
                    return 100;
                const peak = tip.maxOf(tip.lineSeries, root.value);
                return Math.max(90, Math.ceil((peak + 10) / 10) * 10);
            }
            readonly property real netAxisMax: {
                const peak = Math.max(
                    tip.maxOf(tip.rxSeries, 0),
                    tip.maxOf(tip.txSeries, 0));
                return Math.max(1024, peak * 1.15);
            }

            function extractSeries(col) {
                const all = root.graphSamples;
                if (!all || all.length === 0 || col < 0)
                    return [];
                const start = Math.max(0, all.length - tip.maxPoints);
                const out = [];
                for (let i = start; i < all.length; i++) {
                    const row = all[i];
                    out.push(row && row.length > col ? (Number(row[col]) || 0) : 0);
                }
                return out;
            }

            function maxOf(data, fallback) {
                let m = Number(fallback) || 0;
                for (let i = 0; i < data.length; i++) {
                    if (data[i] > m)
                        m = data[i];
                }
                return m;
            }

            function buildSparkPath(data, minVal, maxVal, w, h, close) {
                if (w <= 0 || h <= 0)
                    return "";
                let pts = data;
                if (!pts || pts.length === 0)
                    return "";
                if (pts.length === 1)
                    pts = [pts[0], pts[0]];

                const span = Math.max(1, maxVal - minVal);
                const step = w / (pts.length - 1);
                let path = "";
                for (let i = 0; i < pts.length; i++) {
                    const v = Math.max(minVal, Math.min(maxVal, pts[i]));
                    const px = i * step;
                    const py = h - ((v - minVal) / span) * h;
                    path += (i === 0 ? "M" : " L") + px.toFixed(1) + "," + py.toFixed(1);
                }
                if (close)
                    path += " L" + w.toFixed(1) + "," + h.toFixed(1) + " L0," + h.toFixed(1) + " Z";
                return path;
            }

            readonly property int bodyWidth: tip.isLineGraph
                ? 176
                : (tip.isNetworkGraph
                    ? Math.max(204, netHeader.implicitWidth + 24)
                    : (tip.isDisksGraph
                        ? 220
                        : Math.max(96, tipText.implicitWidth + 28)))
            readonly property int bodyHeight: tip.isLineGraph
                ? 76
                : (tip.isNetworkGraph
                    ? 80
                    : (tip.isDisksGraph
                        ? Math.max(48, disksColumn.implicitHeight + 22)
                        : Math.max(36, tipText.implicitHeight + 18)))

            anchor.item: root
            // Horizontal: el globo nace del borde superior o inferior de la
            // barra. Vertical: nace del costado interior a la altura del anillo.
            anchor.edges: root.vertical
                ? (root.barAtLeft ? Edges.Right : Edges.Left)
                : (root.tipAbove ? Edges.Bottom : Edges.Top)
            anchor.gravity: root.vertical
                ? (root.barAtLeft ? Edges.Right : Edges.Left)
                : (root.tipAbove ? Edges.Top : Edges.Bottom)
            anchor.adjustment: root.vertical ? PopupAdjustment.SlideY : PopupAdjustment.SlideX
            // Punto de anclaje: centro horizontal del anillo en horizontal;
            // en vertical, el centro vertical del anillo pegado al costado
            // interior de la barra (con 6 px de aire).
            anchor.rect.x: (root.vertical
                ? (root.barAtLeft
                    ? Math.round((Theme.barHeight + root.width) / 2 + 6)
                    : -Math.round((Theme.barHeight - root.width) / 2 + 6))
                : Math.round(root.width / 2))
                - ShellLayout.popupAnchorOffsetX(tip.screen)
            // Sin cola: la burbuja flota junto al borde de la barra. Arriba:
            // el borde inferior de la barra en coordenadas del anillo; abajo:
            // el superior (espejado). El +6 deja un aire mínimo contra la barra.
            anchor.rect.y: (root.vertical
                ? Math.round(root.height / 2)
                : (root.tipAbove
                    ? -(Theme.barHeight - root.height) / 2 - 6 + tip.bleed
                    : Math.round((Theme.barHeight + root.height) / 2 + 6 - tip.bleed)))
                - ShellLayout.popupAnchorOffsetY(tip.screen)
            anchor.rect.width: 1
            anchor.rect.height: 1

            implicitWidth: bodyWidth + bleed * 2
            // Aire simétrico: la sombra cabe en ambos bordes.
            implicitHeight: bodyHeight + bleed * 2

            mask: Region { item: bubble }

            Item {
                id: body
                x: tip.bleed
                y: tip.bleed
                width: tip.bodyWidth
                height: tip.bodyHeight

                // Sombra hacia dentro de la pantalla en ambos bordes. En
                // Liquid Glass no hay sombra exterior: el Loader ni siquiera
                // instancia el efecto, como la elevación de la barra.
                Loader {
                    active: !Theme.liquidGlass && !Theme.comic
                    anchors.fill: bubble
                    sourceComponent: Component {
                        MultiEffect {
                            anchors.fill: parent
                            source: bubble
                            blurMax: 24
                            shadowEnabled: true
                            shadowColor: Theme.shadowColor
                            shadowOpacity: 0.20
                            shadowBlur: 0.32
                            shadowHorizontalOffset: root.vertical
                                ? (root.barAtLeft ? 3 : -3)
                                : 0
                            shadowVerticalOffset: root.vertical ? 0 : (root.tipAbove ? -3 : 3)
                        }
                    }
                }

                // Globo de texto: burbuja sin cola, centrada sobre el anillo.
                // El cristal va de fondo (GlassCard — en Liquid Glass pinta
                // el efecto igual que el resto de la shell; en las demás
                // paletas, el relleno plano de siempre) y el texto va como
                // hermano encima: dentro de la tarjeta el shader del cristal
                // sustituiría su capa completa.
                GlassCard {
                    id: bubble
                    anchors.fill: parent
                    radius: ShellLayout.retroRadius(16)
                    fill: Theme.surface
                    bevel: 5
                    comicOutline: 3
                    comicStrong: true
                }

                // Modo texto plano (o respaldo cuando no hay historial/discos).
                Text {
                    id: tipText
                    visible: !tip.graphActive
                    anchors.centerIn: parent
                    text: root.tipText
                    color: Theme.m3OnSurface
                    font.family: Theme.fontUI
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    horizontalAlignment: root.tipText.indexOf("\n") >= 0
                        ? Text.AlignLeft : Text.AlignHCenter
                    lineHeight: 1.25
                    wrapMode: Text.NoWrap
                    elide: Text.ElideNone
                    textFormat: Text.PlainText
                }

                // Modo mini gráfica simple (CPU, RAM, GPU, Swap, Temp).
                Item {
                    visible: tip.isLineGraph
                    anchors.fill: parent
                    anchors.margins: 11

                    Text {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        text: root.label
                        color: Theme.m3OnSurface
                        font.family: Theme.fontUI
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    Row {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        spacing: 5

                        Text {
                            text: Math.round(root.value) + root.unit
                            color: root.progressColor
                            font.family: Theme.fontUI
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: root.secondaryText !== ""
                            text: "· " + root.secondaryText
                            color: Theme.m3Tertiary
                            font.family: Theme.fontUI
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }

                    Item {
                        id: linePlot
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 36

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: Math.round(parent.height / 2)
                            height: 1
                            color: Theme.hairline
                        }

                        Shape {
                            anchors.fill: parent
                            antialiasing: true
                            preferredRendererType: Shape.CurveRenderer

                            ShapePath {
                                fillColor: Qt.alpha(root.progressColor, 0.20)
                                strokeColor: "transparent"

                                PathSvg {
                                    path: tip.isLineGraph
                                        ? tip.buildSparkPath(
                                            tip.lineSeries, tip.lineMin, tip.lineMax,
                                            linePlot.width, linePlot.height, true)
                                        : ""
                                }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: root.progressColor
                                strokeWidth: 1.75
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin

                                PathSvg {
                                    path: tip.isLineGraph
                                        ? tip.buildSparkPath(
                                            tip.lineSeries, tip.lineMin, tip.lineMax,
                                            linePlot.width, linePlot.height, false)
                                        : ""
                                }
                            }
                        }
                    }
                }

                // Modo mini gráfica dual de red (bajada y subida).
                Item {
                    visible: tip.isNetworkGraph
                    anchors.fill: parent
                    anchors.margins: 11

                    Row {
                        id: netHeader
                        anchors.top: parent.top
                        anchors.left: parent.left
                        spacing: 8

                        Text {
                            text: root.label
                            color: Theme.m3OnSurface
                            font.family: Theme.fontUI
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: "↓ " + (root.resources
                                ? root.resources.formatRate(root.resources.networkRxBytes)
                                : "0 B/s")
                            color: Theme.m3Primary
                            font.family: Theme.fontUI
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: "↑ " + (root.resources
                                ? root.resources.formatRate(root.resources.networkTxBytes)
                                : "0 B/s")
                            color: Theme.m3Tertiary
                            font.family: Theme.fontUI
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }

                    Item {
                        id: netPlot
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 38

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: Math.round(parent.height / 2)
                            height: 1
                            color: Theme.hairline
                        }

                        Shape {
                            anchors.fill: parent
                            antialiasing: true
                            preferredRendererType: Shape.CurveRenderer

                            ShapePath {
                                fillColor: Qt.alpha(Theme.m3Primary, 0.20)
                                strokeColor: "transparent"

                                PathSvg {
                                    path: tip.isNetworkGraph
                                        ? tip.buildSparkPath(
                                            tip.rxSeries, 0, tip.netAxisMax,
                                            netPlot.width, netPlot.height, true)
                                        : ""
                                }
                            }

                            ShapePath {
                                fillColor: Qt.alpha(Theme.m3Tertiary, 0.14)
                                strokeColor: "transparent"

                                PathSvg {
                                    path: tip.isNetworkGraph
                                        ? tip.buildSparkPath(
                                            tip.txSeries, 0, tip.netAxisMax,
                                            netPlot.width, netPlot.height, true)
                                        : ""
                                }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Theme.m3Primary
                                strokeWidth: 1.75
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin

                                PathSvg {
                                    path: tip.isNetworkGraph
                                        ? tip.buildSparkPath(
                                            tip.rxSeries, 0, tip.netAxisMax,
                                            netPlot.width, netPlot.height, false)
                                        : ""
                                }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Theme.m3Tertiary
                                strokeWidth: 1.5
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin

                                PathSvg {
                                    path: tip.isNetworkGraph
                                        ? tip.buildSparkPath(
                                            tip.txSeries, 0, tip.netAxisMax,
                                            netPlot.width, netPlot.height, false)
                                        : ""
                                }
                            }
                        }
                    }
                }

                // Modo mini barras de discos montados.
                Column {
                    id: disksColumn
                    visible: tip.isDisksGraph
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Repeater {
                        model: tip.isDisksGraph ? tip.diskList : []

                        delegate: Column {
                            id: diskEntry
                            required property var modelData
                            readonly property int pct: Math.max(0, Math.min(100,
                                Math.round(Number(modelData.percent) || 0)))
                            width: disksColumn.width
                            spacing: 3

                            Item {
                                width: parent.width
                                height: 15

                                Text {
                                    anchors.left: parent.left
                                    anchors.right: diskPctLabel.left
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(diskEntry.modelData.label || "")
                                    color: Theme.m3OnSurface
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    id: diskPctLabel
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: diskEntry.pct + "%"
                                    color: Theme.m3Primary
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    textFormat: Text.PlainText
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 5
                                radius: 2.5
                                color: Theme.hairline

                                Rectangle {
                                    width: Math.max(diskEntry.pct > 0 ? 4 : 0,
                                        Math.round(parent.width * diskEntry.pct / 100))
                                    height: parent.height
                                    radius: parent.radius
                                    color: Theme.m3Primary
                                }
                            }

                            Text {
                                width: parent.width
                                text: root.resources
                                    ? (root.resources.formatBytes(diskEntry.modelData.used)
                                        + " / " + root.resources.formatBytes(diskEntry.modelData.size)
                                        + " · " + root.resources.formatBytes(diskEntry.modelData.avail) + " libres")
                                    : ""
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }
}
