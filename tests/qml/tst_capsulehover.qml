// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest

TestCase {
    id: test
    name: "CapsuleHover"
    when: windowShown
    visible: true
    width: 1000; height: 300
    Loader { id: dock; source: "qrc:/qml/Main.qml" }

    function test_fixedMenuBesideApps() {
        const root = dock.item;
        const tasks = findChild(root, "taskSourceLoader").item.tasks;
        const menuId = "org.sarbalabs.appmenu";
        const options = {edge: 0, blastRadius: 1, iconSize: 30, zoom: 2, hoverDuration: 120,
            extendDock: false, moduleSettings: {[menuId]: {dockHoverEnabled: false}}};
        const saved = {};
        for (const key of Object.keys(options)) saved[key] = dockOptions[key];
        try {
            root.hovering = false;
            testEnvironment.behaviorOptions(options);
            tasks.insert(0, {dockBlock: menuId, dockZone: -1});
            tasks.insert(1, {dockBlock: "#separator-1", dockZone: -1, isSeparator: true});
            tryCompare(root, "layoutCount", tasks.count);
            const menu = findChild(root, "task0"), firstApp = findChild(root, "task2");
            const last = findChild(root, "task" + (tasks.count - 1));
            const capsule = findChild(root, "capsuleBackground");
            const resting = root.layoutMetrics.restingLength;
            function checkFootprint() {
                const rowWidth = last.mapToItem(menu, last.width, 0).x;
                fuzzyCompare(capsule.width, rowWidth + 2 * root.endPadding, 0.02);
            }
            const menuEdgeAtRest = menu.mapToItem(root, menu.width - 1, menu.height / 2);
            root.updatePointer(menuEdgeAtRest);
            root.hovering = true;
            wait(160);
            fuzzyCompare(capsule.width, resting, 0.01);
            // Cross just the gap. The partial wave must use only the space
            // actually taken by the icons, including on the way back to rest.
            const gap = firstApp.mapToItem(menu, 0, 0).x - menu.width;
            root.updatePointer(menu.mapToItem(root, menu.width + gap / 2, menu.height / 2));
            tryVerify(() => firstApp.animatedFactor > 0.1);
            checkFootprint();
            tryVerify(() => Math.abs(firstApp.animatedFactor - 0.5) < 0.001);
            checkFootprint();
            root.updatePointer(firstApp.mapToItem(root, firstApp.width / 2, firstApp.height / 2));
            tryCompare(firstApp, "animatedFactor", 1);
            checkFootprint();
            const peak = capsule.width;
            root.updatePointer(last.mapToItem(root, last.width - 1, last.height / 2));
            tryCompare(last, "animatedFactor", 1);
            fuzzyCompare(capsule.width, peak, 0.01);
            checkFootprint();
            // One pointer event back onto the resting menu must suffice,
            // even if magnification pushed the menu away from that point.
            root.updatePointer(menuEdgeAtRest);
            wait(25);
            checkFootprint();
            tryCompare(capsule, "width", resting);
            checkFootprint();
        } finally {
            root.hovering = false;
            tasks.remove(0, 2);
            testEnvironment.behaviorOptions(saved);
        }
    }
    function test_wideWaveLayoutUpdates_data() {
        return [{tag: "magnification", zoom: 2}, {tag: "lift only", zoom: 1}];
    }
    function test_wideWaveLayoutUpdates(data) {
        const root = dock.item;
        const tasks = findChild(root, "taskSourceLoader").item.tasks;
        const original = tasks.count;
        const options = {blastRadius: 8, zoom: data.zoom, hoverLift: 12, hoverDuration: 120, extendDock: false};
        const saved = {};
        for (const key of Object.keys(options)) saved[key] = dockOptions[key];
        try {
            root.hovering = false;
            testEnvironment.behaviorOptions(options);
            while (tasks.count < 12) tasks.append({dockBlock: "#pinned", decoration: "folder"});
            tryCompare(root, "layoutCount", 12);
            const slot = findChild(root, "task4");
            const axis = slot.scrollPane.parent;
            const clock = findChild(root, "hoverAnimation");
            root.pointerIndex = 4;
            root.hovering = true;
            tryCompare(clock, "running", false);
            compare(slot.animatedFactor, 1);
            let frames = 0, layouts = 0;
            const countFrame = () => ++frames;
            const countLayout = () => ++layouts;
            clock.triggered.connect(countFrame);
            axis.layoutChanged.connect(countLayout);
            try {
                root.pointerIndex = 7;
                tryCompare(clock, "running", false);
                for (let row = 0; row < tasks.count; ++row) {
                    const icon = findChild(root, "task" + row);
                    compare(icon.animatedFactor, icon.factor);
                }
                verify(frames > 0);
                if (data.zoom === 1) compare(layouts, 0);
                else verify(layouts > 0 && layouts <= frames,
                    layouts + " row layouts for " + frames + " animation steps");
            } finally {
                axis.layoutChanged.disconnect(countLayout);
                clock.triggered.disconnect(countFrame);
            }
        } finally {
            root.hovering = false;
            tasks.remove(original, tasks.count - original);
            testEnvironment.behaviorOptions(saved);
        }
    }
    function test_transfer_data() {
        return [{tag: "one neighbor", edge: 0, radius: 1}, {tag: "vertical", edge: 2, radius: 2},
            {tag: "nearest only", edge: 0, radius: 0}, {tag: "across a divider", edge: 0, radius: 1, divider: true}];
    }
    function test_transfer(data) {
        const root = dock.item;
        const tasks = findChild(root, "taskSourceLoader").item.tasks;
        const original = tasks.count;
        const options = {edge: data.edge, blastRadius: data.radius, iconSize: 26, zoom: 2, hoverDuration: 70,
            extendDock: false, moduleSettings: {fixed: {dockHoverEnabled: false}}};
        const saved = {};
        for (const key of Object.keys(options)) saved[key] = dockOptions[key];
        const capsule = findChild(root, "capsuleBackground");
        const along = item => {
            const p = item.mapToItem(root, 0, 0);
            return data.edge < 2 ? p.x : p.y;
        };
        try {
            root.hovering = false;
            testEnvironment.behaviorOptions(options);
            while (tasks.count < 12) tasks.append({dockBlock: tasks.count >= 8 ? "fixed" : "#pinned", decoration: "folder"});
            if (data.divider) {
                for (let row = 4; row < 8; ++row) tasks.setProperty(row, "dockBlock", "org.sarbalabs.unpinned");
                tasks.insert(4, {dockBlock: "#separator-1", isSeparator: true});
            }
            tryCompare(root, "layoutCount", tasks.count);
            const first = findChild(root, "icon0"), last = findChild(root, "icon" + (tasks.count - 1));
            tryVerify(() => Math.abs(root.barLength - root.layoutMetrics.restingLength) < 0.01);
            const resting = root.barLength;
            root.pointerIndex = 3;
            root.hovering = true;
            tryVerify(() => Math.abs(findChild(root, "task3").animatedFactor - 1) < 0.00001);
            const peak = root.barLength, left = along(first), right = along(last);
            verify(peak > resting + 25);
            const a = findChild(root, "task3"), b = findChild(root, data.divider ? "task5" : "task4");
            const p = a.mapToItem(root, a.width / 2, a.height / 2);
            const q = b.mapToItem(root, b.width / 2, b.height / 2);
            for (const t of [0.49, 0.5, 0.51]) {
                root.updatePointer(Qt.point(p.x + t * (q.x - p.x), p.y + t * (q.y - p.y)));
                fuzzyCompare(root.pointerIndex, 3 + t, 0.0001, "continuous pointer index");
            }
            // Sweep and reverse while the previous handoff is still animating.
            for (const at of [3.25, 3.5, 3.75, 4, 4.75, 3.125, 4.5]) {
                root.pointerIndex = at;
                wait(35);
                fuzzyCompare(root.barLength, peak, 0.15, "capsule during handoff at " + at);
                fuzzyCompare(along(first), left, 0.15, "first icon during handoff");
                fuzzyCompare(along(last), right, 0.15, "last icon during handoff");
            }
            // Keep the same capsule over the last magnifying icon, then release
            // it inside the dock when the pointer reaches the fixed module.
            root.pointerIndex = 7;
            wait(160);
            fuzzyCompare(root.barLength, peak, 0.15);
            const fixed = findChild(root, "task" + (data.divider ? 9 : 8));
            for (const fraction of [0.05, 0.5, 0.95]) {
                root.updatePointer(fixed.mapToItem(root, fixed.width * fraction, fixed.height / 2));
                tryVerify(() => Math.abs(root.barLength - resting) < 0.01,
                    600, "first fixed icon must let the dock return to rest");
            }
            root.pointerIndex = 11;
            tryCompare(root, "barLength", resting);
            root.pointerIndex = 3;
            tryVerify(() => root.barLength >= peak - 0.15);
            root.hovering = false;
            tryCompare(root, "barLength", resting);
            const length = data.edge < 2 ? capsule.width : capsule.height;
            fuzzyCompare(length, resting, 0.01);
        } finally {
            root.hovering = false;
            if (data.divider) {
                tasks.remove(4);
                tasks.setProperty(4, "dockBlock", "");
            }
            tasks.remove(original, tasks.count - original);
            testEnvironment.behaviorOptions(saved);
        }
    }
}
