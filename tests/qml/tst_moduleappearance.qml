// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest

TestCase {
    id: test
    name: "ModuleAppearance"
    when: windowShown
    visible: true
    width: 800; height: 300
    Loader { id: dock; source: "qrc:/qml/Main.qml" }

    Component {
        id: fixture
        Item {
            property alias tasks: rows
            ListModel { id: rows; dynamicRoles: true }
        }
    }

    function test_hoverAndIndicatorOverrides() {
        tryCompare(dock, "status", Loader.Ready);
        const root = dock.item;
        const source = findChild(root, "taskSourceLoader");
        source.source = "";
        source.sourceComponent = fixture;
        tryCompare(source, "status", Loader.Ready);
        const tasks = source.item.tasks;
        const usb = "org.sarbalabs.usb", unpinned = "org.sarbalabs.unpinned";
        const changes = {hoverLift: 12, taskDecorations: 2, moduleSettings: {}, indicatorMode: 0};
        const saved = {};
        for (const key of Object.keys(changes)) saved[key] = dockOptions[key];
        try {
            testEnvironment.behaviorOptions(changes);
            tasks.insert(0, {dockBlock: unpinned, IsWindow: true, decoration: "utilities-terminal", moduleEntry: null});
            tasks.insert(1, {dockBlock: "#pinned", IsWindow: true, decoration: "system-file-manager"});
            tasks.insert(2, {dockBlock: usb, moduleEntry: {mounted: true}});
            tasks.insert(3, {dockBlock: usb, moduleEntry: {mounted: false}});
            tryCompare(root, "layoutCount", 4);
            waitForRendering(root);
            const slot = findChild(root, "task0"), pin = findChild(root, "task1");
            const dot = findChild(root, "macIndicator0"), pinDot = findChild(root, "macIndicator1");
            const green = findChild(root, "macIndicator2"), red = findChild(root, "macIndicator3");
            const overlays = findChild(root, "dockIndicators0");
            const effectsOff = {dockHoverEnabled: false, dockIndicatorsEnabled: false};
            function hover(target) {
                const icon = target.iconItem;
                mouseMove(icon, icon.width / 2, icon.height / 2);
            }
            compare(slot.block, unpinned);
            hover(slot);
            tryVerify(() => slot.size > root.base && slot.iconItem.lift > 0);
            verify(dot.visible && pinDot.visible);
            testEnvironment.behaviorOptions({moduleSettings: {[unpinned]: {dockHoverEnabled: false}}});
            tryCompare(slot, "size", root.base);
            compare(slot.iconItem.lift, 0);
            verify(dot.visible);
            hover(pin);
            tryVerify(() => pin.size > root.base && pin.iconItem.lift > 0);
            compare(slot.size, root.base);
            testEnvironment.behaviorOptions({moduleSettings: {[unpinned]: {dockIndicatorsEnabled: false},
                [usb]: effectsOff, "#pinned": effectsOff}});
            hover(slot);
            tryVerify(() => slot.size > root.base && slot.iconItem.lift > 0);
            verify(!dot.visible && pinDot.visible);
            for (const mode of [0, 1, 2]) {
                testEnvironment.behaviorOptions({indicatorMode: mode});
                const indicator = mode === 1 ? "nativeIndicatorStrip" : "customTaskIndicators";
                if (mode !== 0) {
                    verify(!findChild(overlays, indicator));
                    tryVerify(() => !!findChild(findChild(root, "dockIndicators1"), indicator));
                }
                verify(green.volume && green.visible && red.volume && red.visible);
                compare(green.color, "#39bb69");
                compare(red.color, "#e65354");
            }
            testEnvironment.behaviorOptions({moduleSettings: {}});
            tryVerify(() => !!findChild(overlays, "customTaskIndicators"));
        } finally {
            source.source = "qrc:/qml/DemoTasks.qml";
            testEnvironment.behaviorOptions(saved);
            mouseMove(test, 700, 250);
        }
    }
}
