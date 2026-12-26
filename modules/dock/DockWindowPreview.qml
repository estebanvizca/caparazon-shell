import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../icons"

// Vista previa ligera de las ventanas abiertas de una app del dock.
// No captura vídeo ni miniaturas por PipeWire: pinta tarjetas compactas con
// icono, título y estado (activa/minimizada) usando los metadatos que ya
// publica caparazon-wm, y sólo existe en escena mientras está abierta.
PopupWindow {
    id: root

    property Item anchorItem: null
    property var app: null
    property string iconSource: ""
    property var windows: []
    property bool opened: false
    // Borde de la pantalla donde vive el dock: "bottom", "top", "left" o "right".
    property string placement: "bottom"

    readonly property int bleed: 14
    readonly property int gap: 6
    readonly property int anchorInset: Math.max(0, bleed - gap)

    readonly property bool atTop: placement === "top"
    readonly property bool atLeft: placement === "left"
    readonly property bool atRight: placement === "right"
    readonly property bool side: atLeft || atRight

    // En dock horizontal con hasta 4 ventanas las tarjetas van en fila;
    // en dock lateral o con muchas ventanas pasan a columna desplazable.
    readonly property bool horizontalCards: !root.side && root.windows.length <= 4
    readonly property int cardWidth: root.horizontalCards ? 186 : 244
    readonly property int cardHeight: root.horizontalCards ? 74 : 58
    readonly property int cardSpacing: 8
    readonly property int pad: 10
    readonly property int headerHeight: 22

    readonly property int maxBodyWidth: Math.min(790, (screen ? screen.width : 1920) - 64)
    readonly property int maxBodyHeight: Math.min(360, (screen ? screen.height : 1080) - 160)

    readonly property int cardsNaturalWidth: root.horizontalCards
        ? (root.windows.length * root.cardWidth
            + Math.max(0, root.windows.length - 1) * root.cardSpacing)
        : root.cardWidth
    readonly property int cardsNaturalHeight: root.horizontalCards
        ? root.cardHeight
        : (root.windows.length * root.cardHeight
            + Math.max(0, root.windows.length - 1) * root.cardSpacing)

    readonly property int bodyWidth: Math.min(
        root.maxBodyWidth,
        Math.max(196, root.cardsNaturalWidth + root.pad * 2))
    readonly property int bodyHeight: Math.min(
        root.maxBodyHeight,
        root.pad * 2 + root.headerHeight + 8 + Math.max(root.cardHeight, root.cardsNaturalHeight))

    readonly property bool pointerInside: panelHover.hovered

    signal windowSelected(string windowId)
    signal windowCloseRequested(string windowId)
    signal pointerEntered()
    signal pointerExited()

    function open() {
        if (!anchorItem || !windows || windows.length === 0)
            return;
        opened = true;
    }

    function close() {
        if (!opened)
            return;
        opened = false;
    }

    onBodyWidthChanged: if (opened) anchor.updateAnchor()
    onBodyHeightChanged: if (opened) anchor.updateAnchor()

    visible: opened && anchorItem !== null && windows.length > 0
    color: "transparent"
    grabFocus: false

    anchor.item: root.anchorItem
    anchor.edges: root.atTop
        ? Edges.Top
        : root.side
            ? (root.atLeft ? (Edges.Left | Edges.Top) : (Edges.Right | Edges.Top))
            : Edges.Bottom
    anchor.gravity: root.atTop
        ? Edges.Bottom
        : root.side
            ? (root.atLeft ? (Edges.Right | Edges.Bottom) : (Edges.Left | Edges.Bottom))
            : Edges.Top
    anchor.adjustment: root.side
        ? PopupAdjustment.SlideY
        : PopupAdjustment.SlideX

    anchor.rect.x: !root.anchorItem
        ? 0
        : root.side
            ? (root.atLeft
                ? root.anchorItem.width - root.anchorInset
                : root.anchorInset)
            : Math.round(root.anchorItem.width / 2)
    anchor.rect.y: !root.anchorItem
        ? 0
        : root.side
            ? -root.anchorInset
            : (root.atTop
                ? root.anchorItem.height - root.anchorInset
                : root.anchorInset)
    anchor.rect.width: 1
    anchor.rect.height: 1

    implicitWidth: root.bodyWidth + root.bleed * 2
    implicitHeight: root.bodyHeight + root.bleed * 2

    mask: Region { item: body }

    onClosed: close()

    Item {
        id: content
        anchors.fill: parent

        opacity: root.opened ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
        }

        Item {
            id: body
            x: root.bleed
            y: root.bleed
            width: root.bodyWidth
            height: root.bodyHeight

            HoverHandler {
                id: panelHover
                onHoveredChanged: {
                    if (hovered)
                        root.pointerEntered();
                    else
                        root.pointerExited();
                }
            }

            MultiEffect {
                source: bubble
                anchors.fill: bubble
                blurMax: 24
                shadowEnabled: true
                shadowColor: Theme.shadowColor
                shadowOpacity: 0.22
                shadowBlur: 0.34
                shadowHorizontalOffset: root.side ? (root.atLeft ? 3 : -3) : 0
                shadowVerticalOffset: root.side ? 0 : (root.atTop ? 3 : -3)
            }

            Rectangle {
                id: bubble
                anchors.fill: parent
                radius: 16
                color: Theme.surface
                border.width: 1
                border.color: Theme.hairline
            }

            // Cabecera: nombre de la app y contador de ventanas abiertas.
            RowLayout {
                id: header
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    topMargin: root.pad
                    leftMargin: root.pad + 2
                    rightMargin: root.pad + 2
                }
                height: root.headerHeight
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: root.app && root.app.name ? String(root.app.name) : "Ventanas"
                    color: Theme.m3OnSurface
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    visible: root.windows.length > 1
                    text: root.windows.length + " ventanas"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }

            Flickable {
                id: flick
                anchors {
                    top: header.bottom
                    topMargin: 8
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    leftMargin: root.pad
                    rightMargin: root.pad
                    bottomMargin: root.pad
                }
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: root.horizontalCards ? cardsFlow.implicitWidth : width
                contentHeight: root.horizontalCards ? height : cardsFlow.implicitHeight
                interactive: root.horizontalCards
                    ? (contentWidth > width)
                    : (contentHeight > height)

                Grid {
                    id: cardsFlow
                    columns: root.horizontalCards ? Math.max(1, root.windows.length) : 1
                    spacing: root.cardSpacing

                    Repeater {
                        model: root.opened ? root.windows : []

                        delegate: Rectangle {
                            id: card
                            required property var modelData
                            readonly property string winId: String(modelData.id || "")
                            readonly property string winTitle: {
                                const t = String(modelData.title || "").trim();
                                if (t.length > 0)
                                    return t;
                                return root.app && root.app.name
                                    ? String(root.app.name) : "Ventana";
                            }
                            readonly property bool isActive: modelData.active === true
                            readonly property bool isMinimized: modelData.minimized === true

                            width: root.horizontalCards ? root.cardWidth : flick.width
                            height: root.cardHeight
                            radius: 12
                            color: cardHover.hovered ? Theme.chipHover : Theme.chip
                            border.width: (card.isActive || cardHover.hovered) ? 1 : 0
                            border.color: cardHover.hovered
                                ? Theme.m3Primary
                                : Qt.alpha(Theme.m3Primary, 0.55)

                            Behavior on color {
                                ColorAnimation { duration: Theme.durFast }
                            }

                            HoverHandler {
                                id: cardHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.windowSelected(card.winId);
                                    root.close();
                                }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 5

                                // Barra superior de la tarjeta: icono, estado y cerrar.
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    IconImage {
                                        implicitSize: 14
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        source: root.iconSource
                                    }

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: card.isActive
                                            ? Theme.m3Primary
                                            : (card.isMinimized
                                                ? Theme.textDim
                                                : Qt.alpha(Theme.m3OnSurface, 0.45))
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: card.isActive
                                            ? "Activa"
                                            : (card.isMinimized ? "Minimizada" : "Abierta")
                                        color: card.isActive ? Theme.m3Primary : Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }

                                    Rectangle {
                                        id: closeBtn
                                        visible: card.winId.length > 0
                                            && (cardHover.hovered || closeHover.hovered)
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        radius: 9
                                        color: closeHover.hovered
                                            ? Theme.m3ErrorContainer
                                            : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            color: closeHover.hovered
                                                ? Theme.m3OnErrorContainer
                                                : Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                        }

                                        HoverHandler {
                                            id: closeHover
                                            cursorShape: Qt.PointingHandCursor
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.LeftButton
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: function(mouse) {
                                                mouse.accepted = true;
                                                root.windowCloseRequested(card.winId);
                                            }
                                        }
                                    }
                                }

                                // Título de la ventana (hasta 2 líneas en horizontal, 1 en lista).
                                Text {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    text: card.winTitle
                                    color: card.isMinimized
                                        ? Theme.textDim : Theme.m3OnSurface
                                    font.family: Theme.fontUI
                                    font.pixelSize: 12
                                    font.weight: card.isActive ? Font.DemiBold : Font.Medium
                                    wrapMode: root.horizontalCards
                                        ? Text.Wrap : Text.NoWrap
                                    maximumLineCount: root.horizontalCards ? 2 : 1
                                    elide: Text.ElideRight
                                    verticalAlignment: Text.AlignVCenter
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
