import QtQuick
import org.kde.taskmanager as TaskManager
import org.kde.pipewire as PipeWire

// Miniatura real de una ventana en KWin Wayland mediante zkde_screencast_unstable_v1
// y PipeWireSourceItem (DMA-BUF directo en GPU). Sólo mantiene el stream abierto
// mientras `active` es true y el componente está instanciado por el Loader.
Item {
    id: root

    property string windowUuid: ""
    property bool active: false

    readonly property bool streaming: pipewireItem.nodeId > 0
        && (pipewireItem.ready
            || pipewireItem.state === PipeWire.PipeWireSourceItem.Streaming)

    TaskManager.ScreencastingRequest {
        id: screencast
        uuid: root.active ? root.windowUuid : ""
    }

    PipeWire.PipeWireSourceItem {
        id: pipewireItem
        anchors.fill: parent
        nodeId: root.active ? screencast.nodeId : 0
        objectSerial: root.active ? screencast.objectSerial : 0
        allowDmaBuf: true
        visible: nodeId > 0
    }
}
