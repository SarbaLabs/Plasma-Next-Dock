// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// KDE reads the delegate rectangle in surface-local coordinates on Wayland.
// Keep this anchor unrotated even when the dock or its viewports are vertical.
Item {
    id: anchor
    visible: false
    required property Item dock
    required property Item axis
    required property Repeater delegates
    required property var source

    // Coalesce animated geometry updates without postponing publication until
    // the pointer stops. Each window in a stack targets the same mosaic.
    function schedule() {
        if (!updates.running && source?.publishMinimizeTarget) updates.start();
    }
    Timer {
        id: updates
        interval: 50
        onTriggered: {
            if (!dock.Window.window?.visible || !source?.publishMinimizeTarget) return;
            const fullBounds = axis.mapToItem(dock, Qt.rect(0, 0, axis.width, axis.height));
            for (let row = 0; row < delegates.count; ++row) {
                const slot = delegates.slotAt(row);
                if (!slot?.windowIds) continue;
                const pane = slot.scrollPane;
                const bounds = pane?.overflow ? pane.mapToItem(dock, Qt.rect(0, 0, pane.width, pane.height)) : fullBounds;
                const icon = slot.iconItem;
                const rect = icon.mapToItem(dock, Qt.rect(0, 0, icon.width, icon.height));
                const x = Math.round(Math.max(bounds.x, Math.min(rect.x, (bounds.x + bounds.width) - 1)));
                const y = Math.round(Math.max(bounds.y, Math.min(rect.y, (bounds.y + bounds.height) - 1)));
                const width = Math.max(1, Math.round(Math.min((rect.x + rect.width), (bounds.x + bounds.width))) - x);
                const height = Math.max(1, Math.round(Math.min((rect.y + rect.height), (bounds.y + bounds.height))) - y);
                const target = Qt.rect(x, y, width, height);
                if (slot.lastMinimizeTarget === target && slot.publishedIds === slot.windowIds) continue;
                anchor.x = x; anchor.y = y;
                anchor.width = width; anchor.height = height;
                for (const windowRow of slot.stack?.windowRows || [dock.nativeRow(row)])
                    source.publishMinimizeTarget(windowRow, target, anchor);
                slot.lastMinimizeTarget = target;
                slot.publishedIds = slot.windowIds;
            }
        }
    }
}
