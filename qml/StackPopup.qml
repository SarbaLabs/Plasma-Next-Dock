// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Item {
    id: panel
    property var configuration
    property var popupHost
    signal dismiss()
    readonly property var store: popupHost?.host.stackStore
    readonly property string stackId: popupHost?.currentEntry?.id || ""
    readonly property var group: store?.find(stackId)
    readonly property var members: group?.members || []
    readonly property int tile: Math.max(92, Math.ceil(metrics.height*6))
    readonly property int columns: Math.max(1,Math.min(5,Math.ceil(Math.sqrt(members.length)),Math.floor((popupHost?.contentWidthLimit || 500)/tile)))
    readonly property size preferredSize: Qt.size(Math.max(190,columns*tile), heading.implicitHeight + 8
        + Math.min(Math.ceil(members.length/columns)*tile, Math.max(tile, Math.floor((popupHost?.contentHeightLimit || 500)*0.65/tile)*tile)))
    readonly property bool shaped: false
    // Allow time to cross the physical gap, then dismiss a canceled/abandoned drag.
    Timer {
        interval: 1100
        running: !!panel.popupHost?.keyboardSurface && !panel.popupHost.host.stackDragOverDock && !panel.popupHost.overCorridor && !files.containsDrag
        onTriggered: panel.dismiss()
    }
    FontMetrics { id: metrics }
    onGroupChanged: if (stackId && store && !group) Qt.callLater(dismiss)

    Controls.TextField {
        id: heading
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        Accessible.name: i18n("Group name")
        placeholderText: i18n("Applications")
        text: panel.group?.name || ""
        onEditingFinished: if (panel.group && text.trim() !== panel.group.name)
            panel.store.change(panel.stackId,{name:text.trim()})
        onAccepted: grid.forceActiveFocus()
    }
    GridView {
        id: grid
        anchors { top: heading.bottom; topMargin: 8; bottom: parent.bottom; left: parent.left; right: parent.right }
        cellWidth: width/panel.columns
        cellHeight: panel.tile
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !internal.active
        model: panel.members
        Controls.ScrollBar.vertical: Controls.ScrollBar {}
        delegate: Controls.ItemDelegate {
            required property int index
            required property string modelData
            readonly property var details: launcherResolver.describe(modelData)
            width: grid.cellWidth
            height: grid.cellHeight
            hoverEnabled: true
            highlighted: panel.overIndex === index || (internal.active && panel.moveIndex === index)
            Accessible.name: details.name
            onClicked: {
                if (internal.active) return;
                panel.store.activate(modelData);
                panel.dismiss();
            }
            contentItem: Column {
                spacing: 4
                Kirigami.Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(48,parent.width); height: width
                    source: details.icon; roundToIconSize: false
                }
                Controls.Label {
                    width: parent.width; text: details.name
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }
    }
    property point pointer
    property int overIndex: -1
    property string moving: ""
    property int moveIndex: -1
    function indexAtPoint(p) {
        const local = grid.mapFromItem(panel,p);
        return grid.contains(local) ? grid.indexAt(local.x+grid.contentX,local.y+grid.contentY) : -1;
    }
    DragHandler {
        id: internal
        target: null
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onActiveChanged: if (active) {
            const p = panel.mapFromItem(null,centroid.scenePressPosition);
            panel.moving = panel.members[panel.indexAtPoint(p)] || "";
            dockController.captureDragRegion();
        }
        onActiveTranslationChanged: if (active) {
            panel.pointer = panel.mapFromItem(null,centroid.scenePosition);
            panel.moveIndex = panel.indexAtPoint(panel.pointer);
        }
        onGrabChanged: (transition, point) => {
            if (transition !== PointerDevice.UngrabExclusive && transition !== PointerDevice.CancelGrabExclusive) return;
            const member = panel.moving;
            panel.moving = ""; panel.moveIndex = -1;
            if (!member || transition === PointerDevice.CancelGrabExclusive) return;
            const p = panel.mapFromItem(null,point.scenePosition);
            const dest = panel.indexAtPoint(p);
            if (dest >= 0) {
                const list = panel.members.slice();
                const from = list.indexOf(member);
                if (from >= 0 && from !== dest) {
                    list.splice(from,1);
                    list.splice(dest,0,member);
                    panel.store.change(panel.stackId,{members:list});
                }
            } else if (panel.popupHost.host.extractStackMember(panel.stackId,member,panel.mapToItem(panel.popupHost.host,p))) {
                panel.dismiss();
            }
        }
    }
    DropArea {
        id: files
        anchors.fill: grid
        function track(event) {
            panel.pointer = mapToItem(panel,event.x,event.y);
            panel.overIndex = panel.indexAtPoint(panel.pointer);
        }
        onEntered: event => {
            event.accepted = event.hasUrls && (event.supportedActions & Qt.CopyAction) && launcherResolver.classify(event.urls).kind === "documents";
            if (event.accepted) { event.action = Qt.CopyAction; track(event); }
        }
        onPositionChanged: event => { track(event); event.action = Qt.CopyAction; }
        onExited: panel.overIndex = -1
        onDropped: event => {
            track(event);
            const member = panel.members[panel.overIndex];
            if (member && launcherResolver.classify(event.urls).kind === "documents" && panel.store.openFiles(member,event.urls)) {
                event.accept(Qt.CopyAction);
                Qt.callLater(panel.dismiss);
            } else event.accepted = false;
            panel.overIndex = -1;
        }
    }
    Timer {
        interval: 45; repeat: true
        readonly property real yInGrid: panel.pointer.y - grid.y
        running: (files.containsDrag || (internal.active && !!panel.moving)) &&
            ((yInGrid >= 0 && yInGrid < 24 && !grid.atYBeginning) ||
             (yInGrid <= grid.height && yInGrid > grid.height-24 && !grid.atYEnd))
        onTriggered: {
            grid.contentY = Math.max(grid.originY,Math.min(grid.originY+grid.contentHeight-grid.height,
                grid.contentY + (yInGrid < 24 ? -12 : 12)));
            if (files.containsDrag) panel.overIndex = panel.indexAtPoint(panel.pointer);
            else panel.moveIndex = panel.indexAtPoint(panel.pointer);
        }
    }
}
