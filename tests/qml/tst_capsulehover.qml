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
