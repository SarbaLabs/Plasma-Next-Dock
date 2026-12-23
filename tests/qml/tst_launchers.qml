// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest
import org.kde.taskmanager as TaskManager
TestCase {
    name: "NativeLaunchers"
    when: windowShown
    function test_rejectedLauncherEdit() {
        const [a,b] = testLauncherUrls;
        const saved = {values: {launchers:[a], taskSort:0}, saveLaunchers: urls => false};
        const live = createTemporaryObject(Qt.createComponent("qrc:/qml/LiveTasks.qml"), this, {settings:saved});
        tryCompare(live.tasks, "launcherList", [a]);
        verify(!live.togglePinned(a));
        compare(live.tasks.launcherList, [a]);
        verify(!live.togglePinned(b));
        compare(live.tasks.launcherPosition(b), -1);
        verify(!live.insertLaunchers([b], a));
        compare(live.tasks.launcherList, [a]);
        live.tasks.launcherList = [b,a];
        verify(!live.finishMove());
        compare(live.tasks.launcherList, [a]);
        compare(live.tasks.sortMode, TaskManager.TasksModel.SortManual);
    }
    function test_extractAndUnpinGroupAnchor() {
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const component = Qt.createComponent("qrc:/qml/LauncherStacks.qml");
        const store = createTemporaryObject(component, this, {settings: dockSettings, tasks: null, rows: null});
        const pins = ["anchor", "middle", "tail", "member", "other"].map(s => "applications:" + s + ".desktop");
        const [anchor, middle, tail, member, other] = pins;
        const group = {id: "g", members: [anchor, member, other], anchor};
        try {
            verify(dockSettings.apply({launchers: pins, launcherStacks: [group]}));
            verify(store.extract("g", anchor, tail));
            compare(dockSettings.values.launchers, [member, middle, anchor, tail, other]);
            compare(dockSettings.values.launcherStacks[0].anchor, member);
            verify(store.extract("g", member, "", true));
            compare(dockSettings.values.launchers, [other, middle, anchor, tail]);
            compare(dockSettings.values.launcherStacks.length, 0);
            verify(!store.extract("g", member, "", true));
        } finally { dockSettings.apply(saved); }
    }
    function test_moveAndReleaseWholeGroup() {
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const component = Qt.createComponent("qrc:/qml/LauncherStacks.qml");
        const store = createTemporaryObject(component, this, {settings: dockSettings, tasks: null, rows: null});
        const [a, b, c, d, e] = ["a","b","c","d","e"].map(n => "applications:" + n + ".desktop");
        const group = {id: "g", anchor: c, members: [e, a, c]};
        try {
            for (const unpin of [false, true]) {
                verify(dockSettings.apply({launchers: [a,b,c,d,e], launcherStacks: [group]}));
                verify(!store.moveGroup("g", a, true));
                verify(store.moveGroup("g", d, true));
                compare(dockSettings.values.launchers, [b,d,e,a,c]);
                verify(store.moveGroup("g", d, false));
                compare(dockSettings.values.launchers, [b,e,a,c,d]);
                verify(store.releaseGroup("g", unpin));
                compare(dockSettings.values.launcherStacks.length, 0);
                compare(dockSettings.values.launchers, unpin ? [b,d] : [b,e,a,c,d]);
            }
            verify(dockSettings.apply({launchers: [a,b,c,d,e], launcherStacks: [group]}));
            verify(store.releaseGroup("g", false));
            compare(dockSettings.values.launchers, [b,e,a,c,d]);
        } finally { dockSettings.apply(saved); }
    }
    function test_categorySkipsExistingPinsAndAliases() {
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const component = Qt.createComponent("qrc:/qml/LauncherStacks.qml");
        const store = createTemporaryObject(component, this, {settings: dockSettings, tasks: null, rows: null});
        const urls = ["applications:First.desktop", "applications:Second.desktop", testLauncherUrls[1]];
        try {
            verify(dockSettings.apply({launchers: [testLauncherUrls[0]], launcherStacks: []}));
            verify(store.createCategory("Utilities", urls));
            compare(dockSettings.values.launcherStacks[0].members, ["applications:Second.desktop"]);
            compare(dockSettings.values.launcherStacks[0].name, "Utilities");
            verify(!store.createCategory("Utilities", urls));
            compare(dockSettings.values.launchers.length, 2);
        } finally { dockSettings.apply(saved); }
    }
    function test_externalInsertionAndDeduplication() {
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const component = Qt.createComponent("qrc:/qml/LiveTasks.qml");
        const live = component.createObject(this);
        verify(live !== null);
        try {
            dockSettings.apply({launchers: [testLauncherUrls[1]], filterDesktop: false, filterActivity: false});
            tryCompare(live.tasks, "launcherList", dockSettings.values.launchers);
            verify(live.insertLaunchers([testLauncherUrls[0]], testLauncherUrls[1]));
            tryCompare(live.tasks, "launcherList", dockSettings.values.launchers);
            compare(launcherResolver.launcher(dockSettings.values.launchers[0]), "applications:First.desktop");
            compare(dockSettings.values.launchers.length, 2);
            verify(live.insertLaunchers(["applications:First.desktop", testLauncherUrls[0]], ""));
            compare(dockSettings.values.launchers.length, 2);
        } finally {
            dockSettings.apply(saved); live.destroy(); wait(0);
        }
    }
    function test_behaviorFiltersAndSort() {
        const component = Qt.createComponent("qrc:/qml/LiveTasks.qml");
        compare(component.status, Component.Ready, component.errorString());
        // QVariantMap members may be live QML sequence references on newer Qt.
        // Materialize nested launcher lists before the test mutates settings.
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const live = component.createObject(this);
        try {
            dockSettings.apply({groupApplications: false, taskSort: 2, filterDesktop: false,
                filterActivity: false, filterScreen: true, onlyMinimized: true});
            tryCompare(live.tasks, "groupMode", TaskManager.TasksModel.GroupDisabled);
            compare(live.tasks.sortMode, TaskManager.TasksModel.SortLastActivated);
            verify(!live.tasks.separateLaunchers && !live.tasks.taskReorderingEnabled);
            compare(live.tasks.filterByVirtualDesktop, false);
            compare(live.tasks.filterByActivity, false);
            compare(live.tasks.filterByScreen, true);
            compare(live.tasks.screenGeometry, Qt.rect(-1000, 0, 1000, 700));
            compare(live.tasks.filterNotMinimized, true);
            compare(live.collisionTasks.groupMode, TaskManager.TasksModel.GroupDisabled);
            compare(live.collisionTasks.filterByVirtualDesktop, true);
            compare(live.collisionTasks.filterByActivity, true);
            compare(live.collisionTasks.filterNotMinimized, false);
            dockSettings.saveLaunchers([testLauncherUrls[0]]);
            tryCompare(live.tasks, "launcherList", dockSettings.values.launchers);
            compare(live.tasks.sortMode, TaskManager.TasksModel.SortLastActivated);
            compare(saved.launchers, [], "The restoration snapshot must not follow launcher mutations");
            dockSettings.apply({taskSort: 1});
            tryCompare(live.tasks, "sortMode", TaskManager.TasksModel.SortAlpha);
            verify(!live.moveTask(0, 1));
            dockSettings.apply({taskSort: 0});
            tryCompare(live.tasks, "sortMode", TaskManager.TasksModel.SortManual);
            verify(live.tasks.separateLaunchers && live.tasks.taskReorderingEnabled);
        } finally {
            try {
                verify(dockSettings.apply(saved));
                tryCompare(live.tasks, "launcherList", saved.launchers);
            } finally { live.destroy(); wait(0); }
        }
    }
    function test_pinUnpinAndRestoreOrder() {
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const component = Qt.createComponent("qrc:/qml/LiveTasks.qml");
        compare(component.status, Component.Ready, component.errorString());
        let live = component.createObject(this);
        verify(live !== null);
        try {
            verify(live.tasks !== live.collisionTasks);
            compare(live.tasks.groupMode, TaskManager.TasksModel.GroupApplications);
            compare(live.tasks.groupInline, false);
            compare(live.collisionTasks.groupMode, TaskManager.TasksModel.GroupDisabled);
            compare(dockController.model, live.collisionTasks);
            // No compositor/current desktop/activity exists in this headless fixture.
            live.tasks.filterByVirtualDesktop = false;
            live.tasks.filterByActivity = false;
            tryCompare(live.tasks, "launcherCount", 0);
            live.togglePinned(testLauncherUrls[0]);
            tryVerify(() => live.pinned(testLauncherUrls[0]));
            live.togglePinned(testLauncherUrls[1]);
            // The offscreen platform has no window backend, so the concatenated
            // task model has no display columns. Exercise native launcher identity
            // and ordering APIs; visible task rows require a real Wayland session.
            compare(live.tasks.launcherPosition(testLauncherUrls[0]), 0);
            compare(live.tasks.launcherPosition(testLauncherUrls[1]), 1);
            compare(dockSettings.values.launchers.length, 2);
            // Reorder in settings without reconstructing the running model.
            verify(dockSettings.saveLaunchers([testLauncherUrls[1], testLauncherUrls[0]]));
            tryCompare(live.tasks, "launcherList", dockSettings.values.launchers);
            compare(live.tasks.launcherPosition(testLauncherUrls[1]), 0);
            compare(live.tasks.launcherPosition(testLauncherUrls[0]), 1);
            live.togglePinned(testLauncherUrls[1]);
            tryVerify(() => !live.pinned(testLauncherUrls[1]));
            compare(dockSettings.values.launchers.length, 1);
            live.togglePinned(testLauncherUrls[0]);
            tryCompare(live.tasks, "launcherCount", 0);
            compare(dockSettings.values.launchers.length, 0);
        } finally {
            try {
                verify(dockSettings.apply(saved));
                tryCompare(live.tasks, "launcherList", saved.launchers);
            } finally { live.destroy(); wait(0); }
        }
    }
}
