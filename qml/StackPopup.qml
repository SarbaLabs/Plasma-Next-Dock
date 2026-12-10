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
        interactive: !panel.moving && contentHeight > height
        model: panel.moving && panel.destination !== "panel"
            ? panel.members.filter(member => member !== panel.moving) : panel.members
        Controls.ScrollBar.vertical: Controls.ScrollBar {}
        delegate: Controls.ItemDelegate {
            required property int index
            required property string modelData
            readonly property var details: launcherResolver.describe(modelData)
            width: grid.cellWidth
            height: grid.cellHeight
            opacity: modelData === panel.moving ? 0.35 : 1
            hoverEnabled: true
            highlighted: panel.overIndex === index || (panel.moving && panel.moveIndex === index)
            Accessible.name: details.name
            onClicked: {
                if (panel.moving) return;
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
    property string destination: "panel"
    property bool mouseDrag: false
    property bool unpinArmed: false
    property var movingIcon
    Timer {
        id: unpinDelay
        interval: 1000
        running: !!panel.moving && panel.destination === "outside"
        onTriggered: {
            panel.unpinArmed = true;
            dockController.showShortcutCursor(panel.movingIcon, i18n("Unpin"));
        }
    }
    property point lastGlobal
    function trackMember(globalPoint) {
        if (!moving || (lastGlobal.x === globalPoint.x && lastGlobal.y === globalPoint.y)) return;
        lastGlobal = globalPoint;
        pointer = mapFromGlobal(globalPoint);
        const host = popupHost.host;
        destination = host.stackMemberDestination(host.mapFromGlobal(globalPoint), popupHost.containsPanelPoint(panel, pointer));
        if (unpinArmed && destination !== "outside") {
            unpinArmed = false;
            dockController.showShortcutCursor(movingIcon, "");
        }
        moveIndex = destination === "panel" ? indexAtPoint(pointer) : -1;
    }
    function clearMemberDrag() {
        if (!moving) return;
        moving = "";
        mouseDrag = false;
        moveIndex = -1;
        destination = "panel";
        unpinArmed = false;
        dockController.setStackMemberGrab(false);
        dockController.clearShortcutCursor();
        popupHost?.host?.clearStackInsertion();
    }
    Component.onDestruction: clearMemberDrag()
    function releaseMember() {
        if (destination === "outside" && unpinArmed) return store.extract(stackId, moving, "", true);
        if (destination === "pins") return popupHost.host.extractStackMember(stackId, moving);
        if (destination === "panel" && moveIndex >= 0) {
            const list = members.slice();
            const from = list.indexOf(moving);
            if (from >= 0 && from !== moveIndex) {
                list.splice(from, 1);
                list.splice(moveIndex, 0, moving);
                store.change(stackId, {members: list});
            }
        }
        return false;
    }
    Connections {
        target: dockController
        function onStackMemberPointer(global, released) {
            if (!panel.moving) return;
            panel.trackMember(global);
            if (released) panel.finishMember();
        }
    }
    function finishMember() {
        const close = releaseMember();
        clearMemberDrag();
        if (close) Qt.callLater(dismiss);
    }
    DragHandler {
        id: internal
        target: null
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onActiveChanged: if (active && !panel.moving) {
            const p = panel.mapFromItem(null, centroid.scenePressPosition);
            panel.moving = panel.members[panel.indexAtPoint(p)] || "";
            if (panel.moving) {
                panel.movingIcon = launcherResolver.describe(panel.moving).icon;
                dockController.captureDragRegion();
                dockController.showShortcutCursor(panel.movingIcon, "");
                panel.mouseDrag = centroid.device?.type === PointerDevice.Mouse || centroid.device?.type === PointerDevice.TouchPad;
                dockController.setStackMemberGrab(panel.mouseDrag);
                panel.lastGlobal = Qt.point(NaN, NaN);
                panel.trackMember(panel.mapToGlobal(panel.mapFromItem(null, centroid.scenePosition)));
            }
        }
        // Native mouse moves may cross from the popup to the dock window.
        // Touch and stylus updates keep using their original Quick grab.
        onCentroidChanged: if (active && centroid.device && centroid.device.type !== PointerDevice.Mouse
                               && centroid.device.type !== PointerDevice.TouchPad)
            panel.trackMember(panel.mapToGlobal(panel.mapFromItem(null, centroid.scenePosition)))
        onGrabChanged: (transition, point) => {
            // Qt 6.8 may cancel the Quick grab while forwarding a mouse move
            // between popup surfaces. The window observer owns its release.
            if (!panel.moving || panel.mouseDrag) return;
            if (transition === PointerDevice.CancelGrabExclusive) panel.clearMemberDrag();
            if (transition !== PointerDevice.UngrabExclusive) return;
            panel.trackMember(point.globalPosition);
            panel.finishMember();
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
        running: (files.containsDrag || !!panel.moving) &&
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
