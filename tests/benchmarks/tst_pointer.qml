// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest

TestCase {
    name: "PointerCost"
    width: 1000; height: 700
    visible: true
    when: windowShown
    Loader { id: dock; source: "qrc:/qml/Main.qml" }

    function test_sample_data() {
        return [{tag: "horizontal", count: 12, edge: 0},
                {tag: "overflow", count: 60, edge: 0},
                {tag: "vertical", count: 60, edge: 2}];
    }

    // Measure the synchronous pointer work in isolation, not rendering FPS.
    function test_sample(data) {
        const root = dock.item;
        testEnvironment.behaviorOptions({extendDock: true, blastRadius: 8, edge: data.edge});
        const tasks = findChild(root, "taskSourceLoader").item.tasks;
        while (tasks.count < data.count) tasks.append(Object.assign({}, tasks.get(0)));
        tryCompare(root, "layoutCount", data.count);
        wait(50);
        const pane = findChild(root, "pinnedViewport");
        const points = [];
        for (let i = 0; i < 200; ++i)
            points.push(pane.mapToItem(root, pane.width * i / 200, pane.height / 2));
        const times = [];
        let checksum = 0;
        for (let n = 0; n < 8; ++n) {
            const start = Date.now();
            for (let i = 0; i < 2000; ++i) {
                root.updatePointer(points[i % points.length]);
                checksum += root.pointerIndex;
            }
            if (n) times.push(Date.now() - start);
        }
        times.sort((a, b) => a - b);
        verify(checksum > 0);
        console.log(data.tag, "2000 samples (ms)", times.join(","), "median", times[3], "checksum", checksum);
    }
}
