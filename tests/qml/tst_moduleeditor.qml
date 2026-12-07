// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest

TestCase {
    id: test
    name: "ModuleEditor"
    when: windowShown
    visible: true
    width: 600; height: 480
    QtObject {
        id: profile
        property var values: ({moduleSettings: {}, moduleZones: {left: [], center: ["#pinned"], disabled: [], right: ["a"]}})
        function updateModuleSettings(id, changes) {
            const settings = Object.assign({}, values.moduleSettings);
            settings[id] = Object.assign({}, settings[id], changes);
            apply({moduleSettings: settings});
        }
        function apply(changes) { values = Object.assign({}, values, changes); }
    }
    function test_moduleAppearanceDialog() {
        const usb = "org.sarbalabs.usb";
        const saved = profile.values;
        const catalog = {[usb]: {id: usb, name: "Removable media"}};
        profile.values = {moduleZones: {left: [], center: ["#pinned"], right: [usb]},
            moduleSettings: {[usb]: {existing: 42}}};
        try {
            const page = createTemporaryObject(Qt.createComponent("qrc:/qml/ModulesSettings.qml"), test,
                {width, height, profile, catalog});
            const button = findChild(page, "appearance-" + usb);
            verify(button.visible);
            verify(!findChild(page, "appearance-#pinned").visible);
            waitForRendering(page);
            mouseClick(button);
            tryVerify(() => !!findChild(page, "moduleAppearanceWindow"));
            const dialog = findChild(page, "moduleAppearanceWindow");
            verify(dialog && dialog.visible && dialog.removableMedia);
            const hover = findChild(dialog, "moduleHoverControl");
            const indicators = findChild(dialog, "moduleIndicatorControl");
            verify(hover.checked && indicators.checked);
            mouseClick(hover);
            verify(!hover.checked && indicators.checked);
            mouseClick(indicators);
            compare(profile.values.moduleSettings[usb], {existing: 42, dockHoverEnabled: false, dockIndicatorsEnabled: false});
            dialog.close();
            mouseClick(button);
            const reopened = findChild(page, "moduleAppearanceWindow");
            verify(!findChild(reopened, "moduleHoverControl").checked);
            verify(!findChild(reopened, "moduleIndicatorControl").checked);
            reopened.close();
        } finally { profile.values = saved; }
    }
    function test_dragAcrossAndWithinColumns() {
        const page = createTemporaryObject(Qt.createComponent("qrc:/qml/ModulesSettings.qml"), test,
            {width: width, height: height, profile: profile, catalog: {a: {name: "A"}, b: {name: "B"}, c: {name: "C"}}});
        verify(page);
        const left = findChild(page, "moduleColumn0"), off = findChild(page, "moduleColumn1");
        const right = findChild(page, "moduleColumn2");
        function drag(from, row, to, y) {
            tryVerify(() => from.itemAtIndex(row) !== null);
            const start = from.itemAtIndex(row).mapToItem(page, 12, 18);
            const end = to.mapToItem(page, 15, y);
            mouseDrag(page, start.x, start.y, end.x-start.x, end.y-start.y, Qt.LeftButton);
        }
        drag(off, 0, left, 10);
        tryCompare(left, "count", 1);
        compare(profile.values.moduleZones.left, ["#pinned"]);
        drag(right, 0, left, 5);
        tryCompare(left, "count", 2);
        compare(profile.values.moduleZones.left, ["a", "#pinned"]);
        drag(left, 0, left, 75);
        tryVerify(() => profile.values.moduleZones.left[0] === "#pinned");
        drag(left, 1, off, 5);
        tryCompare(off, "count", 1);
        compare(profile.values.moduleZones.disabled, ["b", "c"]);
        page.toggle("b");
        compare(profile.values.moduleZones.disabled, ["c"]);
        compare(profile.values.moduleZones.right, ["b", "c"]);
        page.addSeparator(2);
        page.addSeparator(2);
        page.moveBlock("#separator-2", 0, 0);
        const gear = findChild(page, "configure-#separator-2");
        verify(gear.visible);
        mouseClick(gear);
        tryVerify(() => !!findChild(page, "separatorSettingsWindow"));
        const dialog = findChild(page, "separatorSettingsWindow");
        verify(dialog.visible);
        findChild(dialog, "separatorStyleControl").activated(3);
        const space = findChild(dialog, "separatorSpaceControl");
        space.value = 45;
        space.valueModified();
        compare(profile.values.moduleSettings["#separator-2"], {style: "invisible", space: 45});
        verify(!profile.values.moduleSettings["#separator-1"]);
        dialog.close();
        page.removeSeparator("#separator-1");
        compare(profile.values.moduleZones.left, ["#separator-2", "#pinned"]);
        compare(profile.values.moduleZones.right, ["b", "c"]);
    }
}
