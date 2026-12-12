// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest

TestCase {
    name: "RuntimeCost"
    when: windowShown

    // Compare warm operation batches, keeping setup and logging outside
    // the timed loop. These are diagnostics, never CI timing thresholds.
    function measure(label, count, action) {
        for (let i = 0; i < 10; ++i) action(i);
        const times = [];
        for (let n = 0; n < 7; ++n) {
            const start = Date.now();
            for (let i = 0; i < count; ++i) action(i);
            times.push(Date.now() - start);
        }
        times.sort((a, b) => a - b);
        console.log(label, count, "samples (ms)", times.join(","), "median", times[3]);
    }

    function test_measure() {
        // Only path metadata is read. The launcher fixtures are installed
        // under the temporary XDG roots owned by hoverqmltest.
        const files = ["file:///etc/hosts", "file:///etc/hostname", "file:///etc/os-release", "file:///etc/fstab"];
        compare(launcherResolver.classify(files).kind, "documents");
        const pinned = [testLauncherUrls[0]];
        for (let i = 0; i < 15; ++i) pinned.push("applications:Mock" + i + ".desktop");
        const added = ["applications:Second.desktop", "applications:First.desktop", testLauncherUrls[1]];
        compare(launcherResolver.insert(pinned, added, testLauncherUrls[0]).length, 17);
        measure("classify4", 500, i => launcherResolver.classify(files));
        measure("insert16", 1000, i => launcherResolver.insert(pinned, added, testLauncherUrls[0]));
        measure("settings", 500, i => dockSettings.apply({iconSize: 40 + i % 2}));

        const capsule = Qt.rect(100, 52, 600, 58), band = [Qt.rect(120, 38, 560, 72)];
        const corners = [16, 16, 16, 16], bounds = Qt.rect(0, 0, 800, 110);
        measure("geometry", 10000, i => dockController.setGeometry(capsule, 16, band, 0, corners, bounds, capsule));
        measure("varying", 10000, i => dockController.setGeometry(Qt.rect(100, 52, 600 + i % 20, 58),
            16, band, 0, corners, bounds, capsule));
    }
}
