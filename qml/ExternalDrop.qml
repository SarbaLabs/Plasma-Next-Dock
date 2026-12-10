// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "code/AdaptiveLayout.js" as Adaptive

// Native external DnD only. Internal reordering keeps its existing DragHandler.
DropArea {
    id: root
    objectName: "externalDrop"
    required property var tasksSource
    required property var hitTest
    required property var insertionAt
    required property var resolver
    required property var target
    property bool hasLocalFileTarget: false
    property var moduleEntryAt: null
    property bool runningTask: false
    property bool launcherOffer: false
    property var pinZoneContains: null
    property bool localFiles: false
    property var readModifiers: () => Qt.NoModifier
    property var moduleDrop: null
    property var directoryReceiver: null
    property Flickable scrollView: null
    // The viewport's local x axis runs along all four screen edges.
    readonly property int scrollDirection: {
        if (!enabled || !located || !kind || !scrollView || scrollView.contentWidth <= scrollView.width) return 0;
        const p = scrollView.mapFromItem(root, dragPoint);
        if (!scrollView.contains(p)) return 0;
        const zone = Math.min(28, scrollView.width / 4);
        if (p.x < zone && scrollView.contentX > 0) return -1;
        if (p.x > scrollView.width - zone && scrollView.contentX < scrollView.contentWidth - scrollView.width) return 1;
        return 0;
    }
    property string kind: ""
    property var launchers: []
    property var preview: null
    property var stackAt: null
    property var dropOnStack: null
    property var stackTarget: null
    property int transferModifiers: Qt.NoModifier
    property bool folderInsertion: false
    property bool located: false
    property point dragPoint: Qt.point(0, 0)
    signal groupHovered(int row)
    signal targetChangedDuringDrag(int row)
    signal openedFiles(int row)
    function clear() {
        folderDwell.stop(); folderInsertion = false; preview = null; stackTarget = null;
        runningTask = false; launcherOffer = false; located = false; localFiles = false; kind = ""; launchers = []; dwell.stop();
        target.bind(null, -1);
    }
    function locate(point, afterScroll = false) {
        const modifiers = readModifiers() & (Qt.ControlModifier | Qt.ShiftModifier);
        if (!afterScroll && located && point.x === dragPoint.x && point.y === dragPoint.y && modifiers === transferModifiers) return;
        transferModifiers = modifiers;
        dragPoint = point;
        located = true;
        if (kind === "stackMember") {
            preview = insertionAt(point, kind);
            return;
        }
        if (kind === "applications" || kind === "directories") {
            const entry = moduleEntryAt?.(point);
            const canPin = kind === "applications" && (!runningTask || pinZoneContains(point))
                && !entry?.localFileMove && !fileTarget(entry, modifiers);
            stackTarget = canPin && launchers.length === 1 ? stackAt?.(point) ?? null : null;
            preview = !stackTarget && ((folderInsertion && !transferModifiers) || canPin) ? insertionAt(point, kind) : null;
            return;
        }
        if (kind !== "documents" || !tasksSource) return;
        const row = hitTest(point);
        if (target.valid && target.index.row === row) return;
        targetChangedDuringDrag(row);
        target.bind(tasksSource.tasks, row);
        updateDwell();
    }
    function updateDwell() {
        dwell.stop();
        if (located && !scrollDirection && kind === "documents" && target.valid
            && (target.data("IsWindow") || target.data("IsGroupParent"))) dwell.start();
    }
    function dropKind(plan) {
        if (plan.directoriesOnly && directoryReceiver?.acceptsDirectories()) return "directories";
        return plan.kind || (plan.localFiles && hasLocalFileTarget ? "localFiles" : "");
    }
    function begin(urls, point, fromRunningTask = false, fromLauncher = false) {
        clear();
        const plan = resolver.classify(urls);
        kind = dropKind(plan);
        if (!kind) return false;
        runningTask = fromRunningTask;
        launcherOffer = fromLauncher || fromRunningTask;
        localFiles = !!plan.localFiles;
        launchers = plan.launchers || [];
        locate(point);
        if (kind === "directories") folderDwell.start();
        return true;
    }
    function fileTarget(entry, modifiers) {
        // A .desktop file from a folder is data here. Drags from the launcher menu still pin apps.
        return entry?.fileTransfer && !launcherOffer && kind !== "stackMember" && (kind !== "applications" || localFiles)
            && (!folderInsertion || (modifiers & (Qt.ControlModifier | Qt.ShiftModifier)));
    }
    function actionAt(point, supported, modifiers = readModifiers()) {
        if (runningTask && (kind !== "applications" || !pinZoneContains(point))) return Qt.IgnoreAction;
        const entry = moduleEntryAt?.(point);
        if (fileTarget(entry, modifiers)) {
            if (!entry.acceptsDocuments || entry.enabled === false) return Qt.IgnoreAction;
            const ctrl = modifiers & Qt.ControlModifier, shift = modifiers & Qt.ShiftModifier;
            // Wayland transports a link as a copy when its data offer has no link bit.
            if (ctrl && shift) return (supported & Qt.LinkAction) || (supported & Qt.CopyAction);
            if (shift) return supported & Qt.MoveAction;
            if (ctrl) return supported & Qt.CopyAction;
            // A deferred menu may be cancelled. Never acknowledge a move before the choice.
            return (supported & Qt.CopyAction) || (supported & Qt.LinkAction);
        }
        if (!folderInsertion && entry?.localFileMove) {
            if (!entry.acceptsDocuments || entry.enabled === false) return Qt.IgnoreAction;
            return localFiles && (supported & Qt.MoveAction) ? Qt.MoveAction : Qt.IgnoreAction;
        }
        return kind !== "localFiles" && (supported & Qt.CopyAction) ? Qt.CopyAction : Qt.IgnoreAction;
    }
    function commit(urls, point, supported = Qt.CopyAction | Qt.MoveAction) {
        if (!tasksSource) { clear(); return false; }
        locate(point);
        // Validate the actual payload again at drop time, not just the offer.
        const plan = resolver.classify(urls);
        if (!kind || dropKind(plan) !== kind) { clear(); return false; }
        let accepted = false;
        const modifiers = readModifiers();
        const action = actionAt(point, supported, modifiers);
        if (action === Qt.IgnoreAction) { clear(); return false; }
        if (fileTarget(moduleEntryAt?.(point), modifiers)) {
            accepted = moduleDrop(point, urls, {modifiers, supported, window: root.Window.window, position: root.mapToGlobal(point)});
        } else if (action === Qt.MoveAction) {
            accepted = plan.localFiles && moduleDrop && moduleDrop(point, urls);
        } else if (kind === "applications") {
            if (stackTarget) {
                accepted = plan.launchers.length === 1 && plan.launchers[0] === launchers[0]
                    && stackAt(point) === stackTarget && dropOnStack(plan.launchers[0], stackTarget);
            } else {
                accepted = tasksSource.insertLaunchers(plan.launchers, preview?.before ?? "");
            }
        } else if (kind === "directories") {
            if (folderInsertion) {
                accepted = preview ? directoryReceiver.insertDirectories(preview.moduleId, preview.before, urls)
                                   : directoryReceiver.dropDirectories(urls);
            } else {
                const handled = moduleDrop ? moduleDrop(point, urls) : undefined;
                accepted = handled ?? directoryReceiver.dropDirectories(urls);
            }
        } else if (moduleDrop && moduleDrop(point, urls)) {
            accepted = true;
        } else if (target.valid) {
            const row = target.index.row;
            const index = target.index;
            openedFiles(row);
            tasksSource.tasks.requestOpenUrls(index, urls);
            accepted = true;
        }
        clear();
        return accepted;
    }
    onEntered: event => {
        const point = Qt.point(event.x, event.y);
        event.accepted = event.hasUrls && begin(event.urls, point, event.formats.includes("application/x-pnd-running-task"),
            event.formats.includes("application/x-pnd-launcher"))
            && (actionAt(point, event.supportedActions) !== Qt.IgnoreAction || (event.supportedActions & Qt.CopyAction) || (localFiles && hasLocalFileTarget && (event.supportedActions & Qt.MoveAction)));
        // Keep tracking across the single dock surface, even when the first slot is busy.
        if (event.accepted) event.action = actionAt(point, event.supportedActions);
        else clear();
    }
    onPositionChanged: event => {
        const point = Qt.point(event.x, event.y);
        locate(point);
        // Qt Wayland also needs the move event rejected to display the forbidden cursor.
        const action = actionAt(point, event.supportedActions);
        event.action = action;
        event.accepted = action !== Qt.IgnoreAction;
    }
    onExited: clear()
    onScrollDirectionChanged: updateDwell()
    Timer {
        id: folderDwell
        interval: 2000
        onTriggered: {
            root.folderInsertion = true;
            root.locate(root.dragPoint, true);
        }
    }
    Timer {
        interval: 50
        repeat: true
        running: root.scrollDirection !== 0
        onTriggered: {
            const view = root.scrollView;
            view.contentX = Adaptive.scrollPosition(view.contentX, root.scrollDirection * 14, view.contentWidth, view.width);
            // A stationary pointer now covers a different task.
            root.locate(root.dragPoint, true);
        }
    }
    onDropped: event => {
        const point = Qt.point(event.x, event.y);
        const action = actionAt(point, event.supportedActions);
        if (commit(event.urls, point, event.supportedActions)) event.accept(action);
        else { clear(); event.accepted = false; }
    }
    Timer {
        id: dwell
        interval: 650; repeat: false
        onTriggered: {
            if (!root.tasksSource || !root.target.valid) return;
            const index = root.target.index;
            if (root.target.data("IsGroupParent")) {
                root.groupHovered(index.row);
                return;
            }
            if (!root.target.data("IsWindow")) return;
            // Activation only: never toggle minimization during a drag.
            root.tasksSource.tasks.requestActivate(index);
        }
    }
    Component.onDestruction: clear()
}
