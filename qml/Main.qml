// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Window
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import "code/AdaptiveLayout.js" as Adaptive
import "code/TaskBehavior.js" as Behavior

Item {
    id: root
    readonly property QtObject presentationTasks: dockOptions.demo ? null : taskSource.item?.tasks ?? null
    Mpris.Mpris2Model { id: statusPlayers }
    Loader {
        id: audioService
        active: !dockOptions.demo && (dockOptions.showAudioIndicator !== false || dockOptions.showMediaControls !== false || !!contextMenu.audioTarget)
        source: active ? "AudioService.qml" : ""
    }
    readonly property var taskRows: !dockOptions.demo && typeof dockTaskRows !== "undefined" ? dockTaskRows : null
    function nativeRow(visual) { return taskRows ? taskRows.nativeRow(visual) : visual; }
    function nativeSlot(sourceRow) { return repeater.slotAt(taskRows ? taskRows.visualRow(sourceRow) : sourceRow); }
    readonly property real bounceHeight: dockOptions.bounceEnabled === false ? 0
        : (dockOptions.bounceHeight > 0 ? dockOptions.bounceHeight : Math.min(10, Math.max(6, Math.round(dockOptions.iconSize * 0.18))))
    readonly property bool vertical: dockOptions.edge >= 2
    // Coalesce launcher-to-window row replacement before resizing the surface.
    property int layoutCount: 0
    property int separators: 0
    property int separatorWidths: 0
    property int gapsReplacedBySeparators: 0
    // Each separator adds a slot gap. A custom width already includes its adjacent gaps.
    readonly property real separatorSpace: separatorWidths
        + (separators - gapsReplacedBySeparators) * (dockOptions.iconSpacing ?? 10)
    property var hoverIndexes: []
    property int modelRevision: 0
    function syncTaskCount() {
        ++modelRevision;
        layoutCount = repeater.count;
        let leading = 0, trailing = 0, boundaries = 0, widths = 0, replacedGaps = 0;
        let previousCustomSpace = false;
        const indexes = [];
        for (let row = 0; row < layoutCount; ++row) {
            const slot = repeater.slotAt(row);
            indexes.push(row - boundaries);
            if (slot?.zone < 0) ++leading;
            if (slot?.zone > 0) ++trailing;
            if (slot?.separator) {
                ++boundaries;
                widths += slot.customSpace || 6;
            }
            if (row > 0 && (slot?.customSpace || previousCustomSpace)) ++replacedGaps;
            previousCustomSpace = !!slot?.customSpace;
        }
        hoverIndexes = indexes;
        leadingCount = leading;
        trailingCount = trailing;
        separators = boundaries;
        separatorWidths = widths;
        gapsReplacedBySeparators = replacedGaps;
        zoomFrames.publishWave();
    }
    property int leadingCount: 0
    property int trailingCount: 0
    readonly property var zones: dockOptions.moduleZones || {left: [], center: ["#pinned"], right: []}
    readonly property var blocks: [...zones.left, ...zones.center, ...zones.right]
    function zoneOf(id) {
        return zones.left.includes(id) ? -1 : zones.right.includes(id) ? 1 : 0;
    }
    readonly property bool split: extended
    readonly property bool extended: dockOptions.extendDock ?? false
    readonly property real outputLength: vertical ? outputSize.height : outputSize.width
    // Keep one icon accessible when moving a profile to a much smaller output.
    readonly property int extendedMargin: Math.min(dockOptions.alignmentMargin ?? 0,
        Math.max(0, Math.floor((outputLength - dockOptions.iconSize) / 2)))
    readonly property real availableLength: extended ? Math.max(1, outputLength - 2 * extendedMargin)
        : outputLength - 16 - 2 * endClearance
    // Retain room for an icon even if a saved margin exceeds the new output.
    readonly property int effectiveAlignmentMargin: extended || (dockOptions.dockAlignment ?? 1) === 1 ? 0
        : Math.min(dockOptions.alignmentMargin ?? 0, Math.max(0, Math.floor(availableLength - dockOptions.iconSize)))
    readonly property var layoutMetrics: Adaptive.metrics(layoutCount - separators, dockOptions.iconSize,
        dockOptions.zoom, availableLength - effectiveAlignmentMargin,
        (vertical ? outputSize.width : outputSize.height) - (dockOptions.borderWidth ?? 1),
        dockOptions.spacing === undefined ? 8 : dockOptions.spacing,
        dockOptions.iconSpacing === undefined ? 10 : dockOptions.iconSpacing,
        dockOptions.horizontalPadding === undefined ? 12 : dockOptions.horizontalPadding,
        dockOptions.freeLayout ? 0 : (dockOptions.verticalPadding ?? 10),
        blastRadius, dockOptions.hoverLift === undefined ? 0 : dockOptions.hoverLift, bounceHeight, separatorSpace,
        dockOptions.freeLayout ? dockOptions.capsuleThickness : 0, dockOptions.iconOffset ?? 0)
    readonly property real fitScale: layoutMetrics.scale
    readonly property real base: layoutMetrics.base
    readonly property real edgeSpacing: layoutMetrics.gap
    readonly property real maximum: base * dockOptions.zoom
    // A custom marker can extend inward beyond a thin free capsule even with
    // small icons. Its drawing space is independent of the exclusive zone.
    // The native surface is integer-sized. Snap its inward extent before
    // anchoring artwork at the bottom or right edge of that surface.
    readonly property int depth: Math.ceil(dockOptions.freeLayout && dockOptions.indicatorMode === 2
        ? Math.max(layoutMetrics.depth, Math.min((vertical ? outputSize.width : outputSize.height) - (dockOptions.borderWidth ?? 1),
            edgeSpacing + (dockOptions.indicatorEdgeDistance ?? 2) + 24))
        : layoutMetrics.depth)
    // Keep the popup's parent surface still when a member opens an insertion
    // gap. Older Qt Wayland versions forward moves relative to its old origin.
    readonly property bool stackPopupOpen: !!modulePopup.item?.visible && modulePopup.item.moduleId === "#pinned"
    readonly property real length: extended ? availableLength : Math.min(Math.max(1, availableLength - effectiveAlignmentMargin),
        Math.max(layoutMetrics.length, occupiedLength, stackPopupOpen ? layoutMetrics.restingLength + insertionStride : 0))
    readonly property real taskPadding: (dockOptions.verticalPadding === undefined ? 10 : dockOptions.verticalPadding) * fitScale
    readonly property real endPadding: (dockOptions.horizontalPadding === undefined ? 12 : dockOptions.horizontalPadding) * fitScale
    readonly property bool dockShadowEnabled: dockOptions.dockShadowStrength > 0 && GraphicsInfo.api !== GraphicsInfo.Software
    readonly property bool iconShadowEnabled: dockOptions.iconShadowStrength > 0 && GraphicsInfo.api !== GraphicsInfo.Software
    readonly property int dockShadowPad: dockShadowEnabled ? (dockOptions.dockShadowSize + Math.max(Math.abs(dockOptions.dockShadowX), Math.abs(dockOptions.dockShadowY))) : 0
    readonly property int iconShadowPad: iconShadowEnabled ? (dockOptions.iconShadowSize + Math.max(Math.abs(dockOptions.iconShadowX), Math.abs(dockOptions.iconShadowY))) : 0
    readonly property int shadowExtent: Math.max(dockShadowPad, iconShadowPad)
    readonly property real canvasLength: length + 2 * endClearance
    readonly property real canvasDepth: depth + (dockOptions.borderWidth ?? 1)
    // Add transparent drawing space without moving the dock at an aligned end.
    readonly property real freeLength: Math.max(0, (vertical ? outputSize.height : outputSize.width) - canvasLength)
    readonly property int alignedPad: Math.min(shadowExtent, effectiveAlignmentMargin)
    readonly property int freePad: Math.min(shadowExtent, Math.floor(alignmentFactor === 0.5 ? freeLength / 2 : Math.max(0, freeLength - effectiveAlignmentMargin)))
    readonly property int startPad: extended ? extendedMargin : alignmentFactor === 0 ? alignedPad : freePad
    readonly property int endPad: extended ? extendedMargin : alignmentFactor === 1 ? alignedPad : freePad
    readonly property int surfaceMargin: effectiveAlignmentMargin - alignedPad
    readonly property real modulePopupDepth: reservedThickness + edgeSpacing
    // Wayland requires the popup anchor to lie inside the parent surface.
    // A large edge gap can put it beyond the drawing canvas. Keep the extra
    // transparent space outside the dock's input and exclusive regions.
    readonly property real popupAnchorPad: dockOptions.launcherStacks?.length || (typeof dockModules !== "undefined" && dockModules.entries.some(entry => entry.popup))
        ? Math.max(0, modulePopupDepth + 1 - canvasDepth) : 0
    readonly property real inwardPad: Math.min(Math.max(shadowExtent, popupAnchorPad),
        Math.max(0, (vertical ? outputSize.width : outputSize.height) - canvasDepth))
    width: vertical ? canvasDepth + inwardPad : canvasLength + startPad + endPad
    height: vertical ? canvasLength + startPad + endPad : canvasDepth + inwardPad
    readonly property rect interactionBounds: Qt.rect(vertical ? (dockOptions.edge === 3 ? inwardPad : 0) : startPad,
        vertical ? startPad : (dockOptions.edge === 0 ? inwardPad : 0), vertical ? canvasDepth : canvasLength, vertical ? canvasLength : canvasDepth)
    LauncherStacks { id: stacks; settings: dockSettings; tasks: taskSource.item; rows: root.taskRows }
    readonly property alias stackStore: stacks
    readonly property bool stackDragOverDock: !!documentStackDwell.targetSlot && externalDrop.containsDrag
    property var internalGroupCandidate: null
    readonly property var groupCandidate: dragging ? internalGroupCandidate : externalDrop.stackTarget
    readonly property string groupSource: dragging ? draggedLauncher : (externalDrop.launchers[0] || "")
    readonly property string groupTargetKey: groupCandidate?.launchKey || ""
    readonly property string groupTargetId: groupCandidate?.stack?.id || ""
    property bool groupReady: false
    onGroupTargetKeyChanged: resetStackDwell()
    onGroupTargetIdChanged: resetStackDwell()
    function resetStackDwell() {
        groupReady = false;
        if (groupTargetKey) stackDwell.restart(); else stackDwell.stop();
    }
    Timer { id: stackDwell; interval: 1000; onTriggered: root.groupReady = !!root.groupCandidate }
    // Resolve both gestures against the same slots with the insertion gap
    // removed. The preview animation must never move the target under a still pointer.
    function pinCenter(slot) {
        const position = axisFrame.pinHitLayout.positions[slot.index];
        if (!position) return NaN;
        return position.group.x + position.offset - (slot.scrollPane?.contentX ?? 0) + slot.size / 2;
    }
    function centeredPin(p, source = "", exclude = -1) {
        const axis = axisFrame.mapFromItem(root, p).x;
        for (let i = 0; i < repeater.count; ++i) {
            const slot = repeater.slotAt(i);
            if (i === exclude || !slot?.pinned || !slot.visible || slot.entry || !slot.launchKey
                    || slot.launchKey === source || !insideSlotZone(slot, p)) continue;
            const lane = slot.inputItem;
            const depth = lane.mapFromItem(root, p).y;
            if (depth >= 0 && depth < lane.height && Math.abs(axis - pinCenter(slot)) < slot.size * 0.36)
                return slot;
        }
        return null;
    }
    function internalStackAt(p) {
        return shortcutDrag && !draggedModuleEntry && !draggedStackId && dockController.insideDragRegion(p)
            ? centeredPin(p, draggedLauncher, dragIndex) : null;
    }
    function openStack(slot, forDrop = false) {
        if (!slot?.stack) return;
        modulePopup.active = true;
        if (forDrop) modulePopup.item.keyboardSurface = dockHost.keyboardMenuSurface(true);
        modulePopup.item.showEntry({id: slot.stack.id, moduleId: "#pinned"}, slot.iconItem, Qt.resolvedUrl("StackPopup.qml"));
    }
    function clearStackInsertion() {
        if (externalDrop.kind === "stackMember") externalDrop.clear();
    }
    function stackMemberDestination(point, inPanel) {
        if (inPanel || !dockController.insideDragRegion(point, true)) {
            clearStackInsertion();
            return inPanel ? "panel" : "outside";
        }
        // A member is already pinned. Reuse the positional preview and edge
        // scrolling without starting a file drag or offering it to Trash.
        externalDrop.kind = "stackMember";
        externalDrop.locate(point);
        return externalDrop.pinZoneContains(point) ? "pins" : "dock";
    }
    function extractStackMember(id, member) {
        if (externalDrop.kind !== "stackMember" || (!dockOptions.taskSort && !externalDrop.preview)) return false;
        return stacks.extract(id, member, externalDrop.preview?.before || "");
    }
    property int dragDestination: -1
    property int trashDropRow: -1
    property string draggedLauncher: ""
    property string draggedStackId: ""
    property int dragIndex: -1
    property var draggedModuleEntry: null
    readonly property bool dragging: dragIndex >= 0
    property bool shortcutOutside: false
    property bool removalArmed: false
    property var shortcutIcon
    readonly property bool shortcutDrag: dragging && (draggedModuleEntry
        ? draggedModuleEntry.moduleId === "org.sarbalabs.folders" : draggedLauncher !== "")
    Timer {
        id: removalTimer
        interval: 1000
        onTriggered: {
            root.removalArmed = true;
            dockController.showShortcutCursor(root.shortcutIcon, i18n("Unpin"));
        }
    }
    function setShortcutOutside(outside) {
        if (outside === shortcutOutside) return;
        shortcutOutside = outside;
        removalArmed = false;
        if (outside) {
            dragDestination = dragIndex;
            dockController.showShortcutCursor(shortcutIcon, "");
            removalTimer.restart();
        } else {
            removalTimer.stop();
            dockController.clearShortcutCursor();
        }
    }
    // Use the live row for capabilities: a volume can become busy or disappear
    // between the initial grab and release. Never retarget a replacement row.
    readonly property bool draggingUsbVolume: dragging && draggedModuleEntry?.moduleId === "org.sarbalabs.usb"
    readonly property string trashAction: {
        if (!dragging || !draggedModuleEntry || shortcutDrag || !externalDrop.hasTrash) return "";
        const slot = repeater.slotAt(dragIndex);
        const entry = slot?.entry;
        return entry?.id === draggedModuleEntry.id && entry.moduleId === draggedModuleEntry.moduleId
            && entry.trashDropAction === draggedModuleEntry.trashDropAction
            ? moduleTrashAction(entry) : "";
    }
    function moduleTrashAction(entry) {
        const action = entry?.trashDropAction;
        return action && actionAvailable(entry, action) ? action : "";
    }
    function actionAvailable(entry, action) {
        return entry?.enabled !== false && entry?.actions?.some(item => item.id === action && item.enabled !== false);
    }
    readonly property int tooltipLocation: [PlasmaCore.Types.BottomEdge, PlasmaCore.Types.TopEdge,
        PlasmaCore.Types.LeftEdge, PlasmaCore.Types.RightEdge][dockOptions.edge]
    property Item keyboardItem: null
    readonly property bool keyboardActive: keyboardItem !== null
    onKeyboardActiveChanged: {
        if (!keyboardActive && previewPanel.keyboardOwner) previewPanel.dismiss();
        refreshHover();
    }
    function selectKeyboardRow(row, step = 1) {
        for (let n = 0; n < repeater.count && repeater.slotAt(row)?.separator; ++n)
            row = (row + step + repeater.count) % repeater.count;
        if (repeater.slotAt(row)?.separator) { keyboardItem = null; return; }
        keyboardItem = repeater.slotAt(row);
        const viewport = keyboardItem?.scrollPane;
        if (!viewport || !viewport.overflow) return;
        const icon = keyboardItem.iconItem;
        const rect = icon.mapToItem(viewport.contentItem, Qt.rect(0, 0, icon.width, icon.height));
        if (rect.x < viewport.contentX) viewport.contentX = Math.max(0, rect.x);
        else if (rect.x + rect.width > viewport.contentX + viewport.width)
            viewport.contentX = Math.min(viewport.contentWidth - viewport.width, rect.x + rect.width - viewport.width);
    }
    function beginKeyboard() {
        if (!repeater.count || contextMenu.visibleMenu || dragging || externalDrop.containsDrag) return;
        previewPanel.dismiss();
        selectKeyboardRow(0);
        forceActiveFocus(Qt.ShortcutFocusReason);
    }
    Keys.onPressed: event => {
        if (!keyboardActive || contextMenu.visibleMenu) return;
        const selected = keyboardItem;
        const index = selected.index;
        if (index < 0 || repeater.slotAt(index) !== selected) { keyboardItem = null; return; }
        if (previewPanel.keyboardOwner && event.modifiers === Qt.NoModifier) {
            if (event.key === Qt.Key_Escape) previewPanel.dismiss();
            else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                if (!event.isAutoRepeat && previewPanel.activateKeyboardWindow()) keyboardItem = null;
            } else if (!previewPanel.moveKeyboardSelection(event.key)) return;
            event.accepted = true;
            return;
        }
        if ((event.key === Qt.Key_Menu && event.modifiers === Qt.NoModifier)
            || (event.key === Qt.Key_F10 && event.modifiers === Qt.ShiftModifier)) {
            event.accepted = true;
            if (!event.isAutoRepeat) {
                const icon = selected.iconItem;
                showContextMenu(index, icon.mapToItem(root, icon.width / 2, icon.height / 2));
            }
            return;
        }
        if (event.modifiers !== Qt.NoModifier) return;
        switch (event.key) {
        case Qt.Key_Escape: keyboardItem = null; break;
        case Qt.Key_Home: selectKeyboardRow(0); break;
        case Qt.Key_End: selectKeyboardRow(repeater.count - 1, -1); break;
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
            if (event.isAutoRepeat) break;
            if (!selected.stack && selected.model.IsGroupParent) previewPanel.showForKeyboard(selected.previewOwner);
            else { keyboardItem = null; selected.activateEntry(); }
            break;
        default: {
            const next = vertical ? Qt.Key_Down : Qt.Key_Right;
            const previous = vertical ? Qt.Key_Up : Qt.Key_Left;
            if (event.key !== next && event.key !== previous) return;
            const delta = event.key === next ? 1 : -1;
            selectKeyboardRow((index + delta + repeater.count) % repeater.count, delta);
        }
        }
        event.accepted = true;
    }
    function refreshHover() {
        dockController.setHovered(!!modulePopup.item?.visible || keyboardActive || dockController.pointerHovered || contextMenu.visibleMenu || dragging || externalDrop.containsDrag || previewPanel.displayed);
    }
    onDraggingChanged: { if (dragging) previewPanel.dismiss(); refreshHover(); }
    TaskPreview {
        id: previewPanel
        objectName: "taskPreview"
        dockWindow: root.Window.window
        vertical: root.vertical
        onDisplayedChanged: root.refreshHover()
    }
    function insideSlotZone(slot, position) {
        const pane = slot.scrollPane;
        return !pane?.overflow || pane.contains(pane.mapFromItem(root, position));
    }
    function slotContains(slot, position) {
        return insideSlotZone(slot, position) && slot.inputItem.contains(slot.inputItem.mapFromItem(root, position));
    }
    function taskAt(position, nearest) {
        let result = -1;
        let distance = Infinity;
        for (let i = 0; i < repeater.count; ++i) {
            const slot = repeater.slotAt(i);
            if (!slot || slot.separator || !insideSlotZone(slot, position)) continue;
            const p = slot.inputItem.mapFromItem(root, position.x, position.y);
            if (!nearest && p.x >= 0 && p.y >= 0 && p.x < slot.inputItem.width && p.y < slot.inputItem.height) return i;
            const center = slot.iconItem.mapToItem(root, slot.iconItem.width / 2, slot.iconItem.height / 2);
            const delta = Math.abs(vertical ? position.y - center.y : position.x - center.x);
            if (nearest && delta < distance) { distance = delta; result = i; }
        }
        return result;
    }
    // Only the Trash input lane is a removal target. The dragged icon can
    // cover it visually, so a generic first-hit lookup would select the source.
    function trashAt(position) {
        for (let row = 0; row < repeater.count; ++row) {
            const slot = repeater.slotAt(row);
            if (slot?.entry?.moduleId !== "org.sarbalabs.trash") continue;
            if (slotContains(slot, position)) return row;
        }
        return -1;
    }
    function finishDrag(commit = false, position = null) {
        if (!dragging) return;
        const from = dragIndex, source = draggedModuleEntry;
        const stackId = draggedStackId;
        const to = dragDestination;
        const target = repeater.slotAt(to);
        const moving = repeater.slotAt(from);
        const atTrash = commit && position && trashAt(position) >= 0;
        const outside = commit && position && shortcutDrag && !atTrash && !dockController.insideDragRegion(position);
        const group = commit && groupReady && groupCandidate && internalStackAt(position) === groupCandidate ? groupCandidate : null;
        const groupKey = group?.launchKey, groupId = group?.stack?.id;
        internalGroupCandidate = null;
        let action = atTrash ? trashAction : "";
        if (outside && removalArmed) {
            if (stackId && moving?.stack?.id === stackId) action = "unpin";
            else if (!stackId && !source && moving?.pinned && moving.launchKey === draggedLauncher) action = "unpin";
            else if (source && moving?.entry?.moduleId === source.moduleId && moving.entry.id === source.id
                     && actionAvailable(moving.entry, "remove")) action = "remove";
        }
        setShortcutOutside(false);
        trashDropRow = -1;
        dragIndex = -1;
        dragDestination = -1;
        if (groupKey) {
            stacks.combine(draggedLauncher, groupKey, groupId);
        } else if (action) {
            if (stackId) stacks.releaseGroup(stackId, true);
            else if (source) dockModules.trigger(source.moduleId, source.id, action);
            else if (taskSource.item.pinned(draggedLauncher))
                taskSource.item.togglePinned(draggedLauncher);
        } else if (commit && !outside && !atTrash && from !== to && target && moving) {
            if (source && moving.entry?.id === source.id && moving.entry.moduleId === source.moduleId
                && target.entry?.moduleId === source.moduleId && target.entry.reorderable)
                dockModules.moveEntry(source.moduleId, source.id, target.entry.id);
            else if (stackId && moving.stack?.id === stackId && !dockOptions.taskSort && target.pinned)
                stacks.moveGroup(stackId, target.stack?.anchor || target.launchKey, to > from);
            else if (!stackId && !source && !dockOptions.taskSort && moving.pinned && moving.launchKey === draggedLauncher && target.pinned
                     && taskSource.item.moveTask(nativeRow(from), nativeRow(to)))
                taskSource.item.finishMove();
        }
        draggedStackId = "";
        draggedModuleEntry = null;
        root.refreshHover();
    }
    readonly property real animatedWeight: zoomFrames.wave.total
    readonly property int blastRadius: dockOptions.blastRadius === undefined ? 2 : dockOptions.blastRadius
    readonly property real zoomBudget: Adaptive.zoomBudget(blastRadius)
    readonly property real zoomBudgetScale: Math.min(1, zoomBudget / Math.max(zoomBudget, animatedWeight))
    function magnifiedSize(factor) { return base + (maximum - base) * factor * zoomBudgetScale; }
    readonly property var hoverProfiles: {
        const revision = modelRevision;
        const waveZones = [];
        for (let row = 0; row < repeater.count; ++row) {
            const slot = repeater.slotAt(row);
            if (slot && !slot.separator) waveZones.push(slot.canMagnify ? (split ? slot.zone : 0) : null);
        }
        return Adaptive.hoverProfiles(waveZones, blastRadius);
    }
    HoverAnimation {
        id: zoomFrames
        objectName: "hoverAnimation"
        durationMs: dockOptions.hoverDuration ?? 90
    }
    property real pointerIndex: -10
    property var pointerTask: null
    property string pointerKey: ""
    property real pointerFraction: 0
    // Native proxies may move or replace the launcher while starting its first
    // window. Keep the hover anchor on that service until real pointer movement.
    function remapPointer() {
        if (!hovering || dragging) return;
        let slot = pointerTask;
        if (!slot || slot.index < 0 || repeater.slotAt(slot.index) !== slot) {
            slot = null;
            if (pointerKey) {
                for (let i = 0; i < repeater.count; ++i) {
                    const candidate = repeater.slotAt(i);
                    if (candidate && candidate.launchKey === pointerKey) { slot = candidate; break; }
                }
            }
        }
        if (slot) {
            const replacement = slot !== pointerTask;
            pointerTask = slot;
            pointerIndex = slot.hoverIndex + pointerFraction;
            if (replacement) slot.restoreZoom();
        }
    }
    property bool hovering: dockController.pointerHovered
    property color applicationColor: Kirigami.Theme.highlightColor
    readonly property real barThickness: layoutMetrics.thickness
    readonly property real iconEdge: layoutMetrics.iconEdge
    // The exterior stroke belongs to the capsule only. A hidden stroke or
    // a protruding icon must not leave an empty band in the maximized area.
    readonly property real visibleBorderWidth: bar.borderOpacity > 0 && bar.customBorderColor.a > 0 ? bar.customBorderWidth : 0
    readonly property int reservedThickness: Math.ceil(Math.max(edgeSpacing + barThickness + visibleBorderWidth,
        layoutCount ? iconEdge + base : 0))
    readonly property real alignmentFactor: (dockOptions.dockAlignment ?? 1) / 2
    readonly property real barStart: startPad + endClearance + (length - barLength) * alignmentFactor
    // Row updates its implicit width during polish. Size the painted path from
    // the same slot metrics before polish so an idle frame has the final shape.
    readonly property int insertionRow: externalDrop.preview?.row ?? -1
    readonly property real insertionStride: base + taskRow.spacing
    property real insertionSpace: insertionRow >= 0 ? insertionStride : 0
    Behavior on insertionSpace {
        enabled: externalDrop.located
        NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
    }
    readonly property real occupiedLength: insertionSpace + layoutMetrics.restingLength - (shortcutOutside ? insertionStride : 0)
        + (maximum - base) * animatedWeight * zoomBudgetScale
    readonly property real barLength: extended ? length : Math.min(length, Math.max(1, occupiedLength))

    // Match the exclusive depth, but only along the aligned dock at rest.
    readonly property rect dodgeBounds: {
        if (!dockOptions.freeLayout) return Qt.rect(0, 0, 0, 0);
        const span = extended ? length : Math.min(length, Math.max(1, layoutMetrics.restingLength));
        const start = startPad + endClearance + (length - span) * alignmentFactor;
        return vertical
            ? Qt.rect(dockOptions.edge === 2 ? 0 : width - reservedThickness, start, reservedThickness, span)
            : Qt.rect(start, dockOptions.edge === 1 ? 0 : height - reservedThickness, span, reservedThickness);
    }
    onDodgeBoundsChanged: queueGeometry()
    function updatePointer(position) {
        const coordinate = vertical ? position.y : position.x;
        let before = null, after = null;
        let fromBefore = Infinity, toAfter = Infinity;
        for (let i = 0; i < repeater.count; ++i) {
            const slot = repeater.slotAt(i);
            if (!slot || slot.separator) continue;
            if (!insideSlotZone(slot, position)) continue;
            const pane = slot.scrollPane;
            if (pane?.overflow) {
                const start = slot.mapToItem(pane, 0, 0).x;
                if (start + slot.size <= 0 || start >= pane.width) continue;
            }
            const center = slot.mapToItem(root, slot.size / 2, slot.height / 2);
            const delta = coordinate - (vertical ? center.y : center.x);
            if (delta >= 0 && delta < fromBefore) { before = slot; fromBefore = delta; }
            if (delta <= 0 && -delta < toAfter) { after = slot; toAfter = -delta; }
        }
        pointerTask = fromBefore <= toAfter ? before : after;
        pointerKey = pointerTask ? pointerTask.launchKey : "";
        // Both sides of a gap use the same two centers. Dividing by the
        // nearest icon's own width made the zoom jump backwards at handoff.
        let index = -10;
        if (before && after && before !== after && (!split || before.zone === after.zone)) {
            let t = fromBefore / (fromBefore + toAfter);
            if (before.canMagnify !== after.canMagnify) {
                // Keep the entire fixed icon at rest. Transfer the wave in
                // the physical gap between its edge and the magnifying icon.
                let left = Math.max(0, fromBefore - before.size / 2);
                let right = Math.max(0, toAfter - after.size / 2);
                if (!split && left > 0 && right > 0) {
                    // The expanding row can move the fixed icon away from
                    // the pointer. Let its resting edge still release the
                    // wave in that gap without waiting for another event.
                    const fixed = before.canMagnify ? after : before;
                    const placement = axisFrame.restingLayout.positions[fixed.index];
                    if (placement) {
                        const start = placement.group.x + placement.offset - (fixed.scrollPane?.contentX ?? 0);
                        const axis = axisFrame.mapFromItem(root, position).x;
                        if (fixed === before) left = Math.max(0, Math.min(left, axis - start - base));
                        else right = Math.max(0, Math.min(right, start - axis));
                    }
                }
                t = left + right > 0 ? left / (left + right) : Number(before.canMagnify);
            }
            index = before.hoverIndex + (after.hoverIndex - before.hoverIndex) * t;
        } else if (pointerTask) {
            const delta = pointerTask === before ? fromBefore : -toAfter;
            const beyondEdge = Math.max(0, Math.abs(delta) - pointerTask.size / 2);
            index = pointerTask.hoverIndex;
            if (pointerTask.canMagnify)
                index += Math.sign(delta) * beyondEdge / (pointerTask.size + taskRow.spacing);
        }
        pointerFraction = pointerTask ? index - pointerTask.hoverIndex : 0;
        pointerIndex = index;
    }
    // Keep the hover band continuous between icons. During a crossing, the two
    // neighbours can both be smaller than the icon the pointer just left.
    readonly property real hoverDepth: iconEdge + bounceHeight * fitScale
        + (hovering ? maximum + (dockOptions.hoverLift ?? 0) * fitScale : base)
    onHoverDepthChanged: queueGeometry()
    function syncGeometry() {
        const y = dockOptions.edge === 1 || dockOptions.edge === 3 ? 0 : axisFrame.height - hoverDepth;
        const band = axisFrame.layout.zones.filter(z => z.width > 0).map(z =>
            axisFrame.mapToItem(root, Qt.rect(z.start, y, z.width, hoverDepth)));
        dockController.setGeometry(Qt.rect(bar.x, bar.y, bar.width, bar.height), 0, band, dockOptions.edge, bar.corners, root.interactionBounds, root.dodgeBounds);
    }
    // KDE reads the delegate rectangle in surface-local coordinates on Wayland.
    // Use an unrotated item so vertical docks and clipped ends map correctly.
    Item { id: minimizeAnchor; visible: false }
    Timer {
        id: minimizeUpdates
        interval: 50
        onTriggered: {
            if (!root.Window.window?.visible || !taskSource.item?.publishMinimizeTarget) return;
            const fullBounds = axisFrame.mapToItem(root, Qt.rect(0, 0, axisFrame.width, axisFrame.height));
            for (let row = 0; row < repeater.count; ++row) {
                const slot = repeater.slotAt(row);
                if (!slot?.windowIds) continue;
                const pane = slot.scrollPane;
                const bounds = pane?.overflow ? pane.mapToItem(root, Qt.rect(0, 0, pane.width, pane.height)) : fullBounds;
                const icon = slot.iconItem;
                const rect = icon.mapToItem(root, Qt.rect(0, 0, icon.width, icon.height));
                const x = Math.round(Math.max(bounds.x, Math.min(rect.x, (bounds.x + bounds.width) - 1)));
                const y = Math.round(Math.max(bounds.y, Math.min(rect.y, (bounds.y + bounds.height) - 1)));
                const width = Math.max(1, Math.round(Math.min((rect.x + rect.width), (bounds.x + bounds.width))) - x);
                const height = Math.max(1, Math.round(Math.min((rect.y + rect.height), (bounds.y + bounds.height))) - y);
                const target = Qt.rect(x, y, width, height);
                if (slot.lastMinimizeTarget === target && slot.publishedIds === slot.windowIds) continue;
                minimizeAnchor.x = x; minimizeAnchor.y = y;
                minimizeAnchor.width = width; minimizeAnchor.height = height;
                for (const windowRow of slot.stack?.windowRows || [root.nativeRow(row)])
                    taskSource.item.publishMinimizeTarget(windowRow, target, minimizeAnchor);
                slot.lastMinimizeTarget = target;
                slot.publishedIds = slot.windowIds;
            }
        }
    }
    Connections {
        target: root.Window.window
        function onVisibleChanged() { root.queueGeometry(); }
    }
    function queueMinimizeTargets() {
        if (!dockOptions.demo && !minimizeUpdates.running) minimizeUpdates.start();
    }
    function queueGeometry() {
        Qt.callLater(syncGeometry);
        queueMinimizeTargets();
    }
    onWidthChanged: queueGeometry()
    onHeightChanged: queueGeometry()
    Component.onCompleted: {
        // Size the first layer-shell configure from the populated model.
        // Later row replacements still coalesce through onCountChanged.
        syncTaskCount();
        dockController.setPointerTarget(root);
        queueGeometry();
    }

    Loader {
        id: taskSource
        objectName: "taskSourceLoader"
        source: dockOptions.demo ? "DemoTasks.qml" : "LiveTasks.qml"
        onStatusChanged: if (status === Loader.Error) Qt.exit(1)
    }
    // KDE can replace a launcher delegate with a startup/window delegate during
    // requestActivate(). Retain finite feedback by service identity, never row.
    property var launchFeedback: ({})
    property int launchSerial: 0
    function rememberLaunch(slot) {
        if (!slot || dockOptions.bounceEnabled === false || dockOptions.bounceOnLaunch === false) return;
        if (!slot.launchKey) { slot.requestLaunchBounce(); return; }
        const now = Date.now();
        const entries = {};
        const keys = Object.keys(launchFeedback).filter(key => launchFeedback[key].until > now).slice(-63);
        for (const key of keys) entries[key] = launchFeedback[key];
        const duration = 910 * 100 / Math.max(50, Math.min(200, dockOptions.bounceSpeed || 100))
            * Math.max(1, Math.min(5, dockOptions.bounceCount || 3));
        entries[slot.launchKey] = {token: ++launchSerial, until: now + duration};
        launchFeedback = entries;
        Qt.callLater(resumeLaunchFeedback);
    }
    function resumeLaunchFeedback() {
        for (let i = 0; i < repeater.count; ++i) {
            const slot = repeater.slotAt(i);
            if (slot) slot.resumeLaunchFeedback();
        }
    }
    Connections {
        target: taskSource.item
        ignoreUnknownSignals: true
        function onLaunchRequested(row) { root.rememberLaunch(root.nativeSlot(row)); }
    }
    Loader {
        id: modulePopup
        active: false
        function openEntry(entry, icon) {
            active = true;
            item.showEntry(entry, icon);
        }
        sourceComponent: ModulePopup {
            launcherActions: dockOptions.demo || !taskSource.item ? null : ({
                pinned: url => taskSource.item.pinned(url),
                togglePinned: url => taskSource.item.togglePinned(url),
                categoryMembers: urls => stacks.categoryMembers(urls),
                createCategory: (name, urls) => stacks.createCategory(name, urls)
            })
            host: root
            capsule: bar
            paletteSource: dockPalette
            onVisibleChanged: root.refreshHover()
            onClosed: modulePopup.active = false
        }
    }
    DockPalette { id: dockPalette }
    readonly property var corners: [dockOptions.topLeftRadius, dockOptions.topRightRadius,
        dockOptions.bottomRightRadius, dockOptions.bottomLeftRadius].map(r => r ?? dockOptions.radius ?? 10)
    readonly property real endClearance: extended ? 0 : (dockOptions.borderWidth ?? 1) + Math.min(dockOptions.freeLayout ? dockOptions.capsuleThickness / 2 : dockOptions.iconSize / 2 + (dockOptions.verticalPadding ?? 10), Math.max(0, -Math.min(...corners)))
    CapsuleBackground {
        shadowEnabled: root.dockShadowEnabled
        shadowTint: dockPalette.resolve(dockOptions.dockShadowRole, dockOptions.dockShadowColor ?? "black", dockPalette.shadowColor)
        id: bar
        objectName: "capsuleBackground"
        x: root.vertical ? (dockOptions.edge === 2 ? root.edgeSpacing : root.width - width - root.edgeSpacing) : root.barStart
        y: root.vertical ? root.barStart : (dockOptions.edge === 1 ? root.edgeSpacing : root.height - height - root.edgeSpacing)
        width: root.vertical ? root.barThickness : root.barLength
        height: root.vertical ? root.barLength : root.barThickness
        corners: root.corners
        readonly property color defaultTint: backgroundType !== 4 ? Kirigami.Theme.backgroundColor
            : Kirigami.Theme.backgroundColor.hslLightness < 0.5 ? "#1f1f26" : "#f5f7ff"
        customBackgroundColor: backgroundType === 5
            ? dockPalette.resolve(dockOptions.gradientTopRole, dockOptions.gradientTopColor, Kirigami.Theme.backgroundColor)
            : dockPalette.resolve(dockOptions.backgroundRole, dockOptions.backgroundColor, defaultTint)
        lowerColor: dockPalette.resolve(dockOptions.gradientBottomRole, dockOptions.gradientBottomColor, Kirigami.Theme.highlightColor)
        topOpacity: dockOptions.gradientTopOpacity ?? 1
        bottomOpacity: dockOptions.gradientBottomOpacity ?? 1
        borderOpacity: dockOptions.borderOpacity ?? 1
        backgroundType: dockOptions.backgroundType === undefined ? 0 : dockOptions.backgroundType
        tintOpacity: backgroundType === 4 ? (dockOptions.glassOpacity ?? 0.35) : (dockOptions.backgroundOpacity ?? 1)
        midpoint: (dockOptions.gradientMidpoint ?? 50) / 100
        customBorderWidth: dockOptions.borderWidth === undefined ? 1 : dockOptions.borderWidth
        customBorderColor: dockPalette.resolve(dockOptions.borderRole, dockOptions.borderColor, Kirigami.Theme.disabledTextColor)
        edge: dockOptions.edge
        glowEnabled: dockOptions.glow
        glowPosition: Qt.point(dockController.pointerPosition.x - bar.x, dockController.pointerPosition.y - bar.y)
        glowHovering: dockController.pointerHovered && fillShape.contains(glowPosition)
        glowColor: root.applicationColor
        glowRadius: dockOptions.glowRadius > 0 ? dockOptions.glowRadius : root.maximum
        glowIntensity: (dockOptions.glowIntensity ?? 100) / 100
        glowOpacity: (dockOptions.glowOpacity ?? 30) / 100
        onCornersChanged: root.queueGeometry()
        onXChanged: root.queueGeometry()
        onYChanged: root.queueGeometry()
        onWidthChanged: root.queueGeometry()
        onHeightChanged: root.queueGeometry()
    }
    // Rotate the layout axis only; icons counter-rotate to stay upright.
    Item {
        id: axisFrame
        width: root.length
        height: root.depth
        x: root.interactionBounds.x + (root.interactionBounds.width - width) / 2 + (root.vertical ? (dockOptions.edge === 2 ? -1 : 1) * (dockOptions.borderWidth ?? 1) / 2 : 0)
        y: root.interactionBounds.y + (root.interactionBounds.height - height) / 2 + (!root.vertical ? (dockOptions.edge === 1 ? -1 : 1) * (dockOptions.borderWidth ?? 1) / 2 : 0)
        rotation: root.vertical ? 90 : 0
        readonly property var layout: measure(false)
        readonly property var restingLayout: measure(true)
        readonly property var pinHitLayout: root.insertionRow >= 0 && externalDrop.kind !== "directories" ? measure(false, false) : layout
        function measure(resting, includeGap = true) {
            // Re-read slot identities after inserts, removals and same-count replacements.
            const revision = root.modelRevision;
            const weights = resting || root.maximum === root.base ? null : zoomFrames.wave.weights;
            const items = [];
            for (let row = 0; row <= repeater.count; ++row) {
                if (includeGap && row === root.insertionRow) {
                    const block = externalDrop.preview?.moduleId || "#pinned";
                    items.push({row: -1, block, zone: root.zoneOf(block), width: root.insertionSpace - taskRow.spacing});
                }
                const slot = row < repeater.count ? repeater.slotAt(row) : null;
                if (!slot || (root.shortcutOutside && row === root.dragIndex)) continue;
                const size = slot.separator ? slot.width : weights
                    ? root.magnifiedSize(weights.get(slot) ?? 0) : root.base;
                items.push({row, block: slot.block, zone: slot.zone, width: size, separator: slot.separator, customSpace: slot.customSpace});
            }
            return Adaptive.arrange(items, width, root.endPadding, taskRow.spacing,
                taskRow.spacing + 6 * root.fitScale, root.split, root.alignmentFactor);
        }
        onLayoutChanged: root.queueGeometry()
        component ApplicationPane: Flickable {
            required property string block
            readonly property var group: axisFrame.layout.apps[block]
            readonly property bool overflow: contentWidth > width + 0.001
            x: group?.x ?? 0
            width: group?.width ?? 0
            height: axisFrame.height
            contentWidth: Math.max(width, group?.natural ?? 0)
            contentHeight: height
            clip: overflow
            boundsBehavior: Flickable.StopAtBounds
            interactive: false
            function clampScroll() { contentX = Adaptive.scrollPosition(contentX, 0, contentWidth, width); }
            onContentWidthChanged: Qt.callLater(clampScroll)
            onWidthChanged: Qt.callLater(clampScroll)
            onContentXChanged: root.queueGeometry()
        }
        ApplicationPane { id: pins; objectName: "pinnedViewport"; block: "#pinned" }
        ApplicationPane { id: windows; objectName: "unpinnedViewport"; block: "org.sarbalabs.unpinned" }
        Item {
            id: viewport
            objectName: "centerZone"
            x: axisFrame.layout.centerStart
            width: Math.max(0, axisFrame.layout.centerEnd - x)
            height: axisFrame.height
            Item {
                id: taskRow
                readonly property real spacing: (dockOptions.iconSpacing ?? 10) * root.fitScale
                Repeater {
                    id: repeater
                    function slotAt(row) { return itemAt(row)?.visualSlot ?? null; }
                    model: taskSource.item ? (root.taskRows ? (root.taskRows.taskModel ? root.taskRows : null) : taskSource.item.tasks) : null
                    onItemAdded: Qt.callLater(root.syncTaskCount)
                    onItemRemoved: Qt.callLater(root.syncTaskCount)
                    onCountChanged: { Qt.callLater(root.remapPointer); Qt.callLater(root.syncTaskCount); previewPanel.dismiss(); root.finishDrag(); root.queueGeometry(); }
                    delegate: Item {
                        id: cell
                        required property int index
                        required property var model
                        width: visualSlot.width
                        height: viewport.height
                        property Item visualSlot: Item {
                            id: slot
                            readonly property int index: cell.index
                            readonly property var model: cell.model
                            readonly property int zone: model.dockZone ?? 0
                            readonly property var placement: axisFrame.layout.positions[index]
                            visible: !!placement
                            // Animate the gap within its block when a drag crosses another icon.
                            readonly property real insertionShift: root.insertionRow >= 0 && index >= root.insertionRow
                                && block === (externalDrop.preview?.moduleId || "#pinned") ? root.insertionSpace : 0
                            readonly property Item scrollPane: block === pins.block ? pins : block === windows.block ? windows : null
                            parent: scrollPane && root.dragIndex !== index ? scrollPane.contentItem : axisFrame
                            x: (placement?.offset ?? 0) - insertionShift + (parent === axisFrame
                                ? (placement?.group.x ?? 0) - (scrollPane?.contentX ?? 0) : 0)
                            objectName: "task" + index
                            onZoneChanged: Qt.callLater(root.syncTaskCount)
                            readonly property int nativeIndex: root.taskRows ? model.nativeTaskRow : index
                            readonly property var entry: model.moduleEntry ?? null
                            readonly property bool separator: !!model.isSeparator
                            readonly property string block: model.dockBlock || (dockOptions.demo && !zone || pinned ? "#pinned" : "")
                            readonly property var moduleOptions: block && !block.startsWith("#") ? dockOptions.moduleSettings?.[block] : null
                            readonly property bool showIndicators: moduleOptions?.dockIndicatorsEnabled !== false
                            // Keep logical slots fixed while their artwork makes room for the drop.
                            z: root.dragIndex === index ? 1 : 0
                            transform: Translate {
                                x: {
                                    if (!root.dragging) return slot.insertionShift;
                                    if (root.shortcutOutside) return 0;
                                    if (slot.index === root.dragIndex) {
                                        const p = slot.parent.mapFromItem(null, reorder.centroid.scenePosition.x, reorder.centroid.scenePosition.y);
                                        return p.x - slot.x - slot.size / 2;
                                    }
                                    const stride = (repeater.slotAt(root.dragIndex)?.size ?? root.base) + taskRow.spacing;
                                    if (slot.index > root.dragIndex && slot.index <= root.dragDestination) return -stride;
                                    if (slot.index < root.dragIndex && slot.index >= root.dragDestination) return stride;
                                    return 0;
                                }
                                Behavior on x {
                                    enabled: externalDrop.located || (root.dragging && root.dragIndex !== slot.index)
                                    NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
                                }
                            }
                            onSeparatorChanged: Qt.callLater(root.syncTaskCount)
                            function activateEntry() {
                                if (stack) root.openStack(slot);
                                else if (entry?.popup) modulePopup.openEntry(entry, icon);
                                else if (entry) dockModules.activate(entry.moduleId, entry.id);
                                else if (nativeIndex >= 0) taskSource.item.activate(nativeIndex);
                            }
                            readonly property bool taskHovered: !root.dragging && ((root.hovering && root.pointerTask === slot)
                                || (externalDrop.containsDrag && externalDrop.kind === "documents" && dropTarget.valid && dropTarget.index.row === nativeIndex))
                            onTaskHoveredChanged: if (taskHovered) root.applicationColor = colorLoader.item ? colorLoader.item.dominant : Kirigami.Theme.highlightColor
                            // A divider is a physical gap between two icons, not an extra stop in the zoom wave.
                            readonly property int hoverIndex: root.hoverIndexes[index] ?? index
                            onHoverIndexChanged: {
                                if (root.pointerTask === slot && index >= 0 && root.hovering && !root.dragging)
                                    root.pointerIndex = hoverIndex + root.pointerFraction;
                            }
                            readonly property bool canMagnify: !separator && moduleOptions?.dockHoverEnabled !== false
                            readonly property real factor: canMagnify && root.hovering && !root.dragging
                                && (!root.split || slot.zone === root.pointerTask?.zone) ? Adaptive.hoverWeight(root.hoverProfiles, root.pointerIndex, hoverIndex, root.blastRadius) : 0
                            function restoreZoom() {
                                // A replacement can arrive at a different row. Reconcile
                                // its initial size before painting, without a shrink/grow.
                                animatedFactor = factor;
                                zoomFrames.updateSlot(slot);
                            }
                            property bool componentReady: false
                            property real animatedFactor: 0
                            onFactorChanged: if (componentReady) zoomFrames.updateSlot(slot)
                            Component.onDestruction: if (zoomFrames) zoomFrames.forget(slot)
                            onAnimatedFactorChanged: if (!zoomFrames.advancing) Qt.callLater(zoomFrames.publishWave)
                            readonly property real size: root.magnifiedSize(animatedFactor)
                            property alias menuStatus: taskStatus
                            property alias previewOwner: taskTip
                            readonly property string windowIds: (stack?.windowIds || model.WinIdList || []).join(",")
                            property string publishedIds: ""
                            property rect lastMinimizeTarget
                            onWindowIdsChanged: { publishedIds = ""; root.queueGeometry(); }
                            property alias iconItem: icon
                            property alias inputItem: inputLane
                            readonly property var stack: model.launcherStack ?? null
                            readonly property bool previewStack: root.groupReady && (root.dragging ? root.dragIndex === index : root.groupCandidate === slot)
                            readonly property bool pinned: !!model.IsLauncher || !!model.HasLauncher
                            onIndexChanged: {
                                Qt.callLater(root.syncTaskCount);
                                Qt.callLater(root.remapPointer);
                            }
                            readonly property string launchKey: String(model.LauncherUrlWithoutIcon || model.LauncherUrl || "")
                            property int launchToken: -1
                            function resumeLaunchFeedback() {
                                if (!root) return;
                                const pending = root.launchFeedback[launchKey];
                                if (!pending || pending.until <= Date.now() || pending.token === launchToken) return;
                                launchToken = pending.token;
                                bounce.launch();
                            }
                            onLaunchKeyChanged: { Qt.callLater(root.remapPointer); Qt.callLater(root.resumeLaunchFeedback); }
                            Component.onCompleted: { restoreZoom(); componentReady = true; Qt.callLater(root.remapPointer); Qt.callLater(root.resumeLaunchFeedback); }
                            readonly property var separatorOptions: separator ? dockOptions.moduleSettings?.[block] : null
                            readonly property int customSpace: separatorOptions?.space ?? 0
                            onCustomSpaceChanged: if (separator) Qt.callLater(root.syncTaskCount)
                            width: separator ? (customSpace || 6) * root.fitScale : size
                            Loader {
                                active: slot.separator
                                anchors.horizontalCenter: parent.horizontalCenter
                                readonly property real centerDepth: root.iconEdge + root.base / 2
                                y: (dockOptions.edge === 1 || dockOptions.edge === 3 ? centerDepth : slot.height - centerDepth) - height / 2
                                sourceComponent: SeparatorMark {
                                    objectName: "moduleSeparator" + slot.index
                                    options: slot.separatorOptions ?? ({})
                                    iconSize: dockOptions.iconSize
                                    iconSpacing: dockOptions.iconSpacing ?? 10
                                    fitScale: root.fitScale
                                    capsuleThickness: root.barThickness
                                    paletteSource: dockPalette
                                }
                            }
                            height: viewport.height
                            // Follow the slot along the dock, but keep the capsule's
                            // resting cross-axis geometry throughout icon magnification.
                            Item {
                                visible: !slot.separator
                                width: slot.size
                                height: dockOptions.freeLayout ? root.barThickness : root.base
                                readonly property real edgeInset: dockOptions.freeLayout ? root.edgeSpacing : root.iconEdge
                                y: (dockOptions.edge === 1 || dockOptions.edge === 3)
                                    ? edgeInset
                                    : slot.height - height - edgeInset
                                z: -1
                                DockIndicators {
                                    id: indicators
                                    stack: slot.stack
                                    objectName: "dockIndicators" + slot.index
                                    anchors.centerIn: parent
                                    anchors.alignWhenCentered: false
                                    width: root.vertical ? parent.height : parent.width
                                    height: root.vertical ? parent.width : parent.height
                                    rotation: root.vertical ? -90 : 0
                                    enabledForModule: slot.showIndicators
                                    configuration: dockOptions
                                    task: slot.model
                                    taskIndex: slot.nativeIndex
                                    tasksModel: dockOptions.demo ? null : taskSource.item.tasks
                                    edge: dockOptions.edge
                                    padding: dockOptions.freeLayout ? 0 : root.taskPadding
                                    hovered: slot.taskHovered
                                    decorationExtent: icon.height + icon.lift + bounce.offset + (root.iconEdge - parent.edgeInset)
                                    dominantColor: colorLoader.item ? colorLoader.item.dominant : "transparent"
                                }
                            }
                            function triggerTestBounce() { bounce.test(); }
                            function requestLaunchBounce() { bounce.requestUpdate(true); }
                            TaskBounce {
                                id: bounce
                                objectName: "taskBounce" + slot.index
                                animationsEnabled: dockOptions.bounceEnabled !== false
                                launchEnabled: dockOptions.bounceOnLaunch !== false
                                attentionEnabled: dockOptions.bounceOnAttention !== false
                                attention: !!slot.model.IsDemandingAttention
                                startup: !!slot.model.IsStartup
                                suspended: root.dragging || previewPanel.displayed || dockController.hideRequested
                                amplitude: root.bounceHeight * root.fitScale
                                speed: dockOptions.bounceSpeed || 100
                                repetitions: dockOptions.bounceCount || 3
                            }
                            TaskStatus {
                                id: taskStatus
                                task: slot.model
                                taskIndex: slot.nativeIndex
                                tasksModel: dockOptions.demo ? null : taskSource.item.tasks
                                audio: audioService.item
                                players: statusPlayers
                                nativeEnabled: !dockOptions.demo && !slot.entry
                                audioEnabled: dockOptions.showAudioIndicator !== false || dockOptions.showMediaControls !== false || contextMenu.audioTarget === taskStatus
                                launcherEnabled: dockOptions.showBadges !== false || dockOptions.showProgress !== false
                            }
                            // A task owns its full inward animation envelope down to the
                            // physical screen edge. Bounce never moves its hit target.
                            Item {
                                id: inputLane
                                visible: !slot.separator
                                objectName: "taskInput" + slot.index
                                width: slot.size
                                height: root.iconEdge + slot.size + icon.lift + bounce.amplitude
                                y: (dockOptions.edge === 1 || dockOptions.edge === 3) ? 0 : slot.height - height
                                TapHandler {
                                    enabled: !overlays.audioHovered
                                    onTapped: {
                                        if (reorder.active) return;
                                        if (!slot.stack && slot.model.IsGroupParent && !dockOptions.groupClick) taskTip.showGroupWindows();
                                        else if (!slot.stack && slot.model.IsGroupParent && dockOptions.groupClick === 1) {
                                            previewPanel.dismiss(); taskSource.item.cycle(root.nativeRow(slot.index), 1);
                                        }
                                        else { previewPanel.dismiss(); slot.activateEntry(); }
                                    }
                                }
                                TapHandler {
                                    objectName: "middleClick" + slot.index
                                    acceptedButtons: Qt.MiddleButton
                                    enabled: !slot.entry && !dockOptions.demo && !overlays.audioHovered && dockOptions.middleClick > 0
                                    onTapped: { previewPanel.dismiss(); taskSource.item.middle(root.nativeRow(slot.index)); }
                                }
                            }
                            Rectangle {
                                visible: root.keyboardItem === slot
                                anchors.fill: icon
                                radius: 5
                                color: "transparent"
                                border.width: 2
                                border.color: Kirigami.Theme.focusColor
                                z: icon.z + 1
                            }
                            Item {
                                id: icon
                                visible: !slot.separator
                                objectName: "icon" + slot.index
                                width: slot.size; height: width
                                // After a clockwise rotation, local bottom is the screen's left.
                                readonly property real lift: (dockOptions.hoverLift === undefined ? 0 : dockOptions.hoverLift) * root.fitScale * slot.animatedFactor * root.zoomBudgetScale
                                y: (dockOptions.edge === 1 || dockOptions.edge === 3)
                                    ? root.iconEdge + lift + bounce.offset
                                    : slot.height - height - root.iconEdge - lift - bounce.offset
                                // Bounce and lift move the minimize target inside the existing input band.
                                onYChanged: if (slot.windowIds) root.queueMinimizeTargets()
                                rotation: root.vertical ? -90 : 0
                                opacity: slot.entry?.enabled === false ? 0.45 : (root.dragIndex === slot.index ? 0.65 : 1)
                                readonly property bool active: dockOptions.iconHoverHighlight !== false && slot.taskHovered
                                TaskIconArtwork {
                                    visible: !slot.stack && !slot.previewStack
                                    anchors.centerIn: parent
                                    maximumSize: root.maximum
                                    paintedSize: icon.width
                                    shadowPadding: root.iconShadowPad
                                    shadowEnabled: root.iconShadowEnabled
                                    highlighted: icon.active || (!!root.trashAction && root.trashDropRow === slot.index)
                                    iconSource: {
                                        if (slot.entry?.moduleId === "org.sarbalabs.folders" && modulePopup.item?.visible
                                            && modulePopup.item.currentEntry?.id === slot.entry.id)
                                            return ["go-bottom-symbolic", "go-top-symbolic", "go-first-symbolic", "go-last-symbolic"][dockOptions.edge];
                                        if (slot.entry?.moduleId === "org.sarbalabs.trash" && root.draggingUsbVolume)
                                            return "media-eject";
                                        return slot.entry?.icon || slot.model.decoration;
                                    }
                                    paletteSource: dockPalette
                                }
                                Loader {
                                    anchors.fill: parent
                                    active: !!slot.stack || slot.previewStack
                                    sourceComponent: StackMosaic {
                                        members: slot.previewStack ? [...(root.groupCandidate?.stack?.members || [root.groupTargetKey]), root.groupSource] : slot.stack?.members || []
                                    }
                                }
                                Controls.Label {
                                    visible: slot.previewStack
                                    anchors.bottom: parent.top
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.groupCandidate?.stack ? i18n("Add to group") : i18n("Create group")
                                    background: Rectangle { color: Kirigami.Theme.backgroundColor; radius: 3 }
                                }
                                Loader {
                                    active: slot.entry?.moduleId === "org.sarbalabs.trash" && root.draggingUsbVolume && !root.trashAction
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    width: parent.width * 0.52
                                    height: width
                                    sourceComponent: Rectangle {
                                        color: "#c83232"
                                        radius: width / 2
                                        border.color: "white"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            font.bold: true
                                            font.pixelSize: parent.height * 0.85
                                            color: "white"
                                        }
                                    }
                                }
                                PlasmaCore.ToolTipArea {
                                    id: taskTip
                                    property bool forceWindows: false
                                    function showGroupWindows() {
                                        forceWindows = true;
                                        // An already visible title tooltip may not emit aboutToShow again.
                                        if (previewPanel.toolTip === taskTip) previewPanel.windowsEnabled = true;
                                        showToolTip();
                                    }
                                    onToolTipVisibleChanged: toolTipVisible => {
                                        if (!toolTipVisible) forceWindows = false;
                                    }
                                    objectName: "taskTip" + slot.index
                                    anchors.fill: parent
                                    location: root.tooltipLocation
                                    mainText: slot.stack ? (slot.stack.name || i18n("Applications")) : slot.entry?.tooltip || slot.entry?.name || slot.model.AppName || slot.model.display || ""
                                    textFormat: Text.PlainText
                                    mainItem: previewPanel
                                    interactive: !slot.stack && !slot.entry && (!!slot.model.IsWindow || !!slot.model.IsGroupParent || dockOptions.showMediaControls !== false)
                                    // Deactivating any ToolTipArea schedules dismissal of Plasma's shared popup.
                                    // Settle the active areas when selecting the task, before Enter opens it.
                                    active: !root.dragging && !modulePopup.item?.visible && !contextMenu.visibleMenu && (!root.keyboardActive || root.keyboardItem === slot)
                                    onAboutToShow: {
                                        previewPanel.windowsEnabled = !slot.stack && !slot.entry && (dockOptions.showWindowPreviews !== false || forceWindows);
                                        forceWindows = false;
                                        previewPanel.status = slot.entry || slot.stack ? null : taskStatus;
                                        previewPanel.applicationName = mainText;
                                        previewPanel.applicationIcon = slot.entry?.icon || slot.model.decoration;
                                        if (slot.entry || slot.stack) windowPreviews.clear();
                                        else windowPreviews.select(dockOptions.demo ? null : taskSource.item.tasks, slot.nativeIndex);
                                    }
                                }
                                StatusOverlay {
                                    id: overlays
                                    visible: !slot.stack
                                    anchors.fill: parent
                                    z: 2
                                    status: taskStatus
                                    configuration: dockOptions
                                }
                            }
                            Loader {
                                id: colorLoader
                                active: bar.drawGlow || (slot.showIndicators && dockOptions.indicatorMode === 2
                                    && dockOptions.customIndicatorsEnabled !== false && dockOptions.indicatorColorSource === 1
                                    && indicators.running)
                                sourceComponent: Kirigami.ImageColors {
                                    source: slot.model.decoration
                                    onPaletteChanged: if (slot.taskHovered) root.applicationColor = dominant
                                }
                            }
                            Rectangle {
                                // Each USB partition reports its own state, independently of the task indicator style.
                                readonly property bool volume: typeof slot.entry?.mounted === "boolean"
                                visible: volume || (slot.showIndicators && (dockOptions.indicatorMode === undefined || dockOptions.indicatorMode === 0)
                                    && indicators.running)
                                width: (volume ? 9 : 4) * root.fitScale; height: width; radius: width / 2
                                x: (slot.size - width) / 2
                                objectName: "macIndicator" + slot.index
                                readonly property real dotInset: root.edgeSpacing + (dockOptions.freeLayout ? 0 : 4 * root.fitScale)
                                y: (dockOptions.edge === 1 || dockOptions.edge === 3) ? dotInset : slot.height - dotInset - height
                                color: volume ? (slot.entry.mounted ? "#39bb69" : "#e65354")
                                              : indicators.activeWindow ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                border.width: volume ? 1 : 0
                                border.color: "#77202020"
                                // A horizontal mark also identifies the unmounted state without relying on hue.
                                Loader {
                                    active: parent.volume && !slot.entry.mounted
                                    anchors.centerIn: parent
                                    width: parent.width * 0.55
                                    height: Math.max(1, parent.height * 0.18)
                                    rotation: root.vertical ? -90 : 0
                                    sourceComponent: Rectangle { color: "white"; radius: height / 2 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    function overflowingPaneAt(point) {
        for (const pane of [pins, windows])
            if (pane.overflow && pane.contains(pane.mapFromItem(root, point))) return pane;
        return null;
    }
    function scrollWheel(event, axis) {
        const pixel = event.pixelDelta;
        const angle = event.angleDelta;
        // A diagonal gesture belongs to one handler only. Honour pixel scrolling
        // when supplied, otherwise use traditional wheel-angle increments.
        const delta = (pixel.x || pixel.y) ? pixel : Qt.point(angle.x / 2, angle.y / 2);
        const selectedAxis = delta.y ? Qt.Vertical : Qt.Horizontal;
        if (selectedAxis !== axis || (!delta.x && !delta.y)) {
            event.accepted = false;
            return;
        }
        const viewport = overflowingPaneAt(Qt.point(event.x, event.y));
        if (!viewport) {
            const row = root.taskAt(Qt.point(event.x, event.y), false);
            if (row < 0 || root.nativeRow(row) < 0 || dockOptions.demo || dockOptions.wheelAction !== 1) { event.accepted = false; return; }
            const direction = Behavior.wheelCycle(axis === Qt.Vertical ? angle.y : angle.x,
                axis === Qt.Vertical ? pixel.y : pixel.x);
            if (direction) taskSource.item.cycle(root.nativeRow(row), direction);
            event.accepted = true;
            return;
        }
        viewport.contentX = Adaptive.scrollPosition(viewport.contentX,
            -(axis === Qt.Vertical ? delta.y : delta.x), viewport.contentWidth, viewport.width);
        root.updatePointer(Qt.point(event.x, event.y));
        event.accepted = true;
    }
    component DockWheelHandler: WheelHandler {
        target: null
        enabled: (pins.overflow || windows.overflow || dockOptions.wheelAction === 1) && !contextMenu.visibleMenu
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.scrollWheel(event, orientation)
    }
    // Receive wheel events in fixed, unrotated coordinates, including the edge
    // corridor. Never attach scrolling input to the moving task content.
    DockWheelHandler { orientation: Qt.Vertical }
    DockWheelHandler { orientation: Qt.Horizontal }
    DragHandler {
        id: reorder
        objectName: "reorderHandler"
        enabled: !dockOptions.demo
        target: null
        acceptedButtons: Qt.LeftButton
        cursorShape: active ? Qt.ClosedHandCursor : Qt.ArrowCursor
        onActiveChanged: {
            if (active) {
                const p = root.mapFromItem(null, centroid.scenePressPosition.x, centroid.scenePressPosition.y);
                const row = root.taskAt(p, false);
                const slot = repeater.slotAt(row);
                if (slot && !slot.entry && !slot.pinned && slot.nativeIndex >= 0 && slot.launchKey) {
                    previewPanel.dismiss();
                    launcherResolver.dragTaskLauncher(root.Window.window, slot.launchKey);
                    return;
                }
                root.draggedStackId = slot?.stack?.id || "";
                const hasTrash = externalDrop.hasTrash;
                // USB volumes can also be dragged to show why the target is unavailable.
                root.draggedModuleEntry = slot?.entry?.reorderable || slot?.entry?.moduleId === "org.sarbalabs.folders" || (hasTrash
                    && (slot?.entry?.moduleId === "org.sarbalabs.usb" || root.moduleTrashAction(slot?.entry)))
                    ? slot.entry : null;
                root.dragIndex = root.draggedModuleEntry || slot?.pinned ? row : -1;
                root.draggedLauncher = slot?.launchKey ?? "";
                root.dragDestination = root.dragIndex;
                if (root.dragging) {
                    dockController.setHovered(true);
                    if (root.shortcutDrag) {
                        root.shortcutIcon = slot.stack ? launcherResolver.mosaicIcon(slot.stack.members)
                                                      : slot.entry?.icon || slot.model.decoration;
                        dockController.captureDragRegion();
                        const current = root.mapFromItem(null, centroid.scenePosition);
                        root.setShortcutOutside(!dockController.insideDragRegion(current));
                        root.internalGroupCandidate = root.internalStackAt(current);
                    }
                }
            }
        }
        onGrabChanged: (transition, point) => {
            if (transition === PointerDevice.UngrabExclusive) root.finishDrag(true, root.mapFromItem(null, point.scenePosition));
            else if (transition === PointerDevice.CancelGrabExclusive) root.finishDrag();
        }
        onActiveTranslationChanged: {
            if (!active || !root.dragging) return;
            const p = root.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y);
            root.trashDropRow = externalDrop.hasTrash && (root.shortcutDrag || root.trashAction) ? root.trashAt(p) : -1;
            root.setShortcutOutside(root.shortcutDrag && root.trashDropRow < 0 && !dockController.insideDragRegion(p));
            root.internalGroupCandidate = root.shortcutOutside || root.trashDropRow >= 0 ? null : root.internalStackAt(p);
            if (root.shortcutOutside || root.groupCandidate || root.trashDropRow >= 0 || (root.draggedModuleEntry ? !root.draggedModuleEntry.reorderable : dockOptions.taskSort)) {
                root.dragDestination = root.dragIndex;
                return;
            }

            if (!root.draggedModuleEntry) {
                if (!externalDrop.pinZoneContains(p)) {
                    root.dragDestination = root.dragIndex;
                    return;
                }
                const axis = axisFrame.mapFromItem(root, p).x;
                let preceding = root.dragIndex;
                for (let i = 0; i < repeater.count; ++i) {
                    const slot = repeater.slotAt(i);
                    if (!slot?.pinned || slot.entry || !slot.visible) continue;
                    if (axis < root.pinCenter(slot)) {
                        root.dragDestination = i <= root.dragIndex ? i : preceding;
                        return;
                    }
                    preceding = i;
                }
                root.dragDestination = preceding;
                return;
            }
            // Hit-test layout positions, independent of animated translations.
            let nearest = root.dragIndex, distance = Infinity;
            for (let i = 0; i < repeater.count; ++i) {
                const slot = repeater.slotAt(i);
                if (!slot?.entry?.reorderable || slot.entry.moduleId !== root.draggedModuleEntry.moduleId) continue;
                const pane = slot.scrollPane;
                if (pane?.overflow && i !== root.dragIndex &&
                    (slot.x + slot.size <= pane.contentX || slot.x >= pane.contentX + pane.width)) continue;
                const axis = slot.parent.mapFromItem(root, p.x, p.y).x;
                const delta = Math.abs(axis - slot.x - slot.size / 2);
                if (delta < distance) { nearest = i; distance = delta; }
            }
            root.dragDestination = nearest;
        }
    }
    function dismissKeyboardMenu() {
        if (modulePopup.item?.keyboardSurface) modulePopup.item.close();
    }
    function toggleApplicationsMenu() {
        for (let i = 0; i < repeater.count; ++i) {
            const slot = repeater.slotAt(i);
            if (slot?.entry?.moduleId === "org.sarbalabs.appmenu" && slot.entry.popup) {
                if (modulePopup.item?.visible) modulePopup.item.close();
                else {
                    modulePopup.active = true;
                    modulePopup.item.keyboardSurface = dockHost.keyboardMenuSurface();
                    modulePopup.item.showEntry(slot.entry, slot.iconItem);
                }
                return;
            }
        }
    }
    function showContextMenu(row, position) {
        previewPanel.dismiss();
        const slot = repeater.slotAt(row);
        if (slot?.stack) {
            contextMenu.showAt(position, null, -1, null, {}, null, slot.stack.id);
            return;
        }
        contextMenu.showAt(position, dockOptions.demo ? null : taskSource.item, root.nativeRow(row),
                           row >= 0 && root.nativeRow(row) >= 0 ? repeater.slotAt(row)?.menuStatus : null,
                           root.taskRows?.settingsForRow(row) || {}, row >= 0 ? repeater.slotAt(row)?.entry : null);
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        onTapped: eventPoint => root.showContextMenu(dockOptions.demo ? -1 : root.taskAt(eventPoint.position, false), eventPoint.position)
    }
    ExternalDrop {
        id: externalDrop
        scrollView: located ? root.overflowingPaneAt(dragPoint) : null
        anchors.fill: parent
        enabled: !dockOptions.demo && !root.dragging
        tasksSource: taskSource.item
        resolver: launcherResolver
        target: dropTarget
        hitTest: point => {
            const row = root.taskAt(point,false);
            return repeater.slotAt(row)?.stack ? -1 : root.nativeRow(row);
        }
        directoryReceiver: typeof dockModules === "undefined" ? null : dockModules
        readonly property bool hasTrash: typeof dockModules !== "undefined" && dockModules.entries.some(entry => entry.moduleId === "org.sarbalabs.trash")
        hasLocalFileTarget: typeof dockModules !== "undefined" && dockModules.entries.some(entry => entry.localFileMove || entry.fileTransfer)
        moduleEntryAt: point => repeater.slotAt(root.taskAt(point, false))?.entry
        readModifiers: () => dockController.dropModifiers()
        moduleDrop: (point, urls, context) => {
            const entry = moduleEntryAt(point);
            if (entry?.acceptsDocuments === undefined) return undefined;
            if (context && modulePopup.item?.visible)
                context.window = modulePopup.item.contextAnchor.Window.window;
            return entry.acceptsDocuments && dockModules.dropDocuments(entry.moduleId, entry.id, urls, context || {});
        }
        // Resolve launcher aliases once per drag, outside the pointer-motion path.
        readonly property var pinnedIds: kind === "applications"
            ? dockSettings.values.launchers.map(url => String(url).startsWith("applications:") ? String(url) : launcherResolver.launcher(url)) : []
        readonly property bool addingLauncher: launchers.some(id => !pinnedIds.includes(id))
        // A running task may be pinned only in the launcher section. Use layout
        // coordinates plus the visible gap so animated icons never fight hit testing.
        pinZoneContains: point => {
            const zone = root.zoneOf("#pinned");
            const axis = axisFrame.mapFromItem(root, point).x;
            const pinOrder = root.blocks.indexOf("#pinned");
            const margin = Math.max(taskRow.spacing / 2, root.base / 4);
            let start = 0, end = axisFrame.width;
            if (root.split) {
                if (zone < 0) end = viewport.x + margin;
                else if (zone > 0) start = viewport.x + viewport.width - margin;
                else { start = viewport.x; end = start + viewport.width; }
            }
            for (let row = 0; row < repeater.count; ++row) {
                const slot = repeater.slotAt(row);
                if (!slot || !slot.visible || slot.pinned || (root.split && slot.zone !== zone)) continue;
                const pane = slot.scrollPane;
                const x = pane?.overflow ? pane.x : slot.mapToItem(axisFrame, 0, 0).x;
                const width = pane?.overflow ? pane.width : slot.width;
                if (root.blocks.indexOf(slot.block) < pinOrder) start = Math.max(start, x + width - margin);
                else { end = Math.min(end, x + margin); break; }
            }
            return axis >= start && axis <= end;
        }
        readonly property string singleLauncher: kind === "applications" && launchers.length === 1 ? launchers[0] : ""
        readonly property string sourcePin: singleLauncher ? stacks.pin(singleLauncher) : ""
        readonly property bool alreadyGrouped: !!sourcePin && stacks.stacks.some(s => s.members.includes(sourcePin))
        stackAt: point => singleLauncher && !alreadyGrouped && pinZoneContains(point)
            ? root.centeredPin(point, sourcePin || singleLauncher) : null
        dropOnStack: (source, slot) => root.groupReady && root.groupCandidate === slot
            && stacks.combine(source, slot.launchKey, slot.stack?.id, true)
        insertionAt: (point, payloadKind) => {
            const folders = payloadKind === "directories";
            if (!folders && (dockOptions.taskSort || (payloadKind !== "stackMember" && !addingLauncher) || !pinZoneContains(point))) return null;
            if (payloadKind === "stackMember" && root.centeredPin(point)) return null;
            let last = null, firstTrailing = repeater.count;
            const pinOrder = root.blocks.indexOf("#pinned");
            for (let row = 0; row < repeater.count; ++row) {
                const slot = repeater.slotAt(row);
                if (!slot || !slot.visible) continue;
                if (folders) {
                    if (!slot.entry?.directoryInsertion) continue;
                } else if (!slot.pinned || slot.entry) {
                    if (!last && firstTrailing === repeater.count) {
                        if (root.blocks.indexOf(slot.block) > pinOrder) firstTrailing = row;
                    }
                    continue;
                }
                last = slot;
                if (folders ? slot.mapFromItem(root, point).x < slot.size / 2 : axisFrame.mapFromItem(root, point).x < root.pinCenter(slot))
                    return {row: row, before: folders ? slot.entry.id : slot.launchKey, moduleId: slot.entry?.moduleId};
            }
            if (folders && !last) return null; // Empty or automatically sorted provider.
            return {row: last ? last.index + 1 : firstTrailing, before: "", moduleId: last?.entry?.moduleId};
        }
        function updateStackHover() {
            const slot = located && kind === "documents" ? repeater.slotAt(root.taskAt(dragPoint,false)) : null;
            const next = slot?.stack ? slot : null;
            if (next === documentStackDwell.targetSlot) return;
            documentStackDwell.targetSlot = next;
            if (next) documentStackDwell.restart(); else documentStackDwell.stop();
        }
        onLocatedChanged: updateStackHover()
        onDragPointChanged: updateStackHover()
        onGroupHovered: row => {
            const slot = root.nativeSlot(row);
            if (slot) previewPanel.showForDrag(slot.previewOwner);
        }
        onTargetChangedDuringDrag: row => {
            if (row >= 0 && previewPanel.dragOwner !== root.nativeSlot(row)?.previewOwner)
                previewPanel.endDrag();
        }
        onContainsDragChanged: {
            if (containsDrag) previewPanel.dismiss();
            else previewPanel.leaveDock();
            root.refreshHover();
        }
        onDropped: previewPanel.endDrag()
        onOpenedFiles: row => root.rememberLaunch(root.nativeSlot(row))
    }
    Timer {
        id: documentStackDwell
        property var targetSlot: null
        interval: 450
        onTriggered: if (targetSlot?.stack && externalDrop.located && externalDrop.kind === "documents"
                         && !(modulePopup.item?.visible && modulePopup.item.currentEntry?.id === targetSlot.stack.id))
            root.openStack(targetSlot, true)
    }
    ModuleSettingsHost { id: moduleSettingsWindow; profile: dockSettings }
    ContextMenu {
        onReleaseGroupRequested: (id, unpin) => stacks.releaseGroup(id, unpin)
        launcherPopup: modulePopup.item
        onConfigureModuleRequested: (module, appearance) => moduleSettingsWindow.open(module, appearance)
        id: contextMenu
        objectName: "dockMenu"
        onOpenedChanged: root.refreshHover()
        onTestBounceRequested: row => {
            previewPanel.dismiss();
            const slot = root.nativeSlot(row);
            if (slot) slot.triggerTestBounce();
        }
    }
    Controls.Label {
        anchors.centerIn: bar
        visible: repeater.count === 0
        text: qsTr("Plasma Next Dock")
    }
    Connections {
        target: dockController
        function onPointerPositionChanged() { root.updatePointer(dockController.pointerPosition); }
        function onPointerHoveredChanged() { root.refreshHover(); }
    }
}
