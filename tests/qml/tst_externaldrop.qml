// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest
import "qrc:/qml" as Dock

TestCase {
    id: test
    name: "ExternalDrop"
    width: 400; height: 400; visible: true
    when: windowShown
    QtObject {
        id: fakeTasks
        property int opens: 0
        property int activations: 0
        property var received: []
        function requestOpenUrls(index, urls) { opens++; received = urls; }
        function requestActivate(index) { activations++; }
        function makeModelIndex(row, child) { return {row: row, child: child}; }
    }
    QtObject {
        id: fakeSource
        property var tasks: fakeTasks
        property var pins: []
        property string before: ""
        function insertLaunchers(urls, anchor) { pins = urls; before = anchor; return true; }
    }
    QtObject {
        id: fakeTarget
        property bool valid: false
        property var index: ({row: -1})
        function bind(model, row) { valid = model !== null && row >= 0; index = {row: row}; }
        property bool group: false
        function data(role) { return role === "IsWindow" || (group && role === "IsGroupParent"); }
    }
    Component {
        id: dropComponent
        Dock.ExternalDrop {
            width: 300; height: 300
            tasksSource: fakeSource
            resolver: launcherResolver
            target: fakeTarget
            hitTest: point => point.x < 200 ? 0 : -1
            insertionAt: (point, kind) => kind === "applications" ? {row: 1, before: "applications:Second.desktop"} : null
        }
    }
    function init() { failOnWarning(/.*(TypeError|ReferenceError).*/); fakeTarget.group = false; fakeTasks.opens = 0; fakeTasks.activations = 0; fakeSource.pins = []; fakeTarget.bind(null, -1); }
    Component { id: viewportFixture; Flickable { width: 300; height: 300; contentWidth: 1000 } }
    function test_overflowScroll_data() {
        return [{tag: "document", urls: ["file:///tmp/document.txt"]},
                {tag: "launcher", urls: [testLauncherUrls[0]]}];
    }
    function test_overflowScroll(data) {
        const view = createTemporaryObject(viewportFixture, test);
        const drop = createTemporaryObject(dropComponent, test, {scrollView: view});
        drop.hitTest = point => Math.floor((point.x + view.contentX) / 40);
        drop.insertionAt = point => ({row: drop.hitTest(point), before: String(drop.hitTest(point))});
        const end = Qt.point(295, 150), start = Qt.point(5, 150), middle = Qt.point(150, 150);
        verify(drop.begin(data.urls, end));
        tryVerify(() => view.contentX >= 210);
        compare(fakeTasks.activations, 0);
        if (drop.kind === "documents") compare(fakeTarget.index.row, drop.hitTest(end));
        drop.locate(middle);
        const paused = view.contentX;
        wait(120);
        compare(view.contentX, paused);
        drop.locate(start);
        tryVerify(() => view.contentX < paused);
        drop.clear();
        const cancelled = view.contentX;
        wait(120);
        compare(view.contentX, cancelled);
        view.contentX = 694;
        verify(drop.begin(data.urls, end));
        tryCompare(view, "contentX", 700);
        compare(drop.scrollDirection, 0);
        if (drop.kind === "documents") compare(fakeTarget.index.row, drop.hitTest(end));
        verify(drop.commit(data.urls, end));
        if (data.tag === "launcher") compare(fakeSource.before, String(drop.hitTest(end)));
        view.contentWidth = view.width;
        verify(drop.begin(data.urls, end));
        compare(drop.scrollDirection, 0);
        drop.clear();
    }
    function test_runningTaskPinsOnlyInLauncherSection() {
        const drop = createTemporaryObject(dropComponent, test);
        const urls = [testLauncherUrls[0]];
        const modulePoint = Qt.point(250, 40), pins = Qt.point(45, 40);
        drop.pinZoneContains = point => point.x < 100;
        verify(drop.begin(urls, modulePoint, true));
        compare(drop.actionAt(modulePoint, Qt.CopyAction), Qt.IgnoreAction);
        compare(drop.preview, null);
        drop.locate(pins);
        compare(drop.preview.before, "applications:Second.desktop");
        compare(fakeSource.pins.length, 0);
        verify(!drop.commit(urls, modulePoint));
        compare(fakeSource.pins.length, 0);
        verify(drop.begin(urls, modulePoint, true));
        verify(drop.commit(urls, pins));
        compare(fakeSource.pins, ["applications:First.desktop"]);
        compare(fakeSource.before, "applications:Second.desktop");
        verify(!drop.runningTask);
    }
    function test_localMoveTarget() {
        const drop = createTemporaryObject(dropComponent, test);
        drop.hasLocalFileTarget = true;
        let busy = false;
        drop.moduleEntryAt = point => point.x > 200 ? {localFileMove: true, acceptsDocuments: !busy} : null;
        let moves = 0;
        drop.moduleDrop = () => { ++moves; return true; };
        const trash = Qt.point(240, 40), app = Qt.point(40, 40);
        for (const urls of [["file:///tmp"], ["file:///tmp/report.txt"], ["file:///tmp/local.desktop"]]) {
            verify(drop.begin(urls, trash));
            compare(drop.actionAt(trash, Qt.CopyAction), Qt.IgnoreAction);
            verify(!drop.commit(urls, trash, Qt.CopyAction));
            verify(drop.begin(urls, trash));
            compare(drop.actionAt(trash, Qt.MoveAction), Qt.MoveAction);
            verify(drop.commit(urls, trash, Qt.MoveAction));
        }
        compare(moves, 3);
        const urls = ["file:///tmp/report.txt"];
        verify(drop.begin(urls, trash));
        busy = true;
        compare(drop.actionAt(trash, Qt.MoveAction | Qt.CopyAction), Qt.IgnoreAction);
        compare(drop.actionAt(app, Qt.MoveAction | Qt.CopyAction), Qt.CopyAction);
        verify(!drop.commit(urls, trash));
        verify(drop.begin(urls, trash));
        drop.clear();
        verify(testEnvironment.externalDrag(drop, trash, urls, 0));
        verify(!testEnvironment.externalDrag(drop, Qt.point(242, 40), urls, 1));
        verify(testEnvironment.externalDrag(drop, app, urls, 1));
        testEnvironment.externalDrag(drop, app, urls, 3);
        verify(drop.begin(urls, trash));
        busy = false;
        compare(drop.actionAt(trash, Qt.MoveAction | Qt.CopyAction), Qt.MoveAction);
        drop.clear();
        verify(drop.begin(["https://example.org/file"], trash));
        verify(!drop.commit(["https://example.org/file"], trash));
        verify(drop.begin(["file:///tmp/local.desktop"], app));
        verify(!drop.commit(["file:///tmp/local.desktop"], app));
        compare(moves, 3);
        compare(fakeTasks.opens, 0);
    }
    function test_folderTransferModifiers() {
        const drop = createTemporaryObject(dropComponent, test);
        const folder = Qt.point(220, 40), urls = ["file:///tmp"];
        const offered = Qt.CopyAction | Qt.MoveAction;
        let modifiers = Qt.NoModifier, received = null;
        drop.readModifiers = () => modifiers;
        drop.moduleEntryAt = () => ({fileTransfer: true, acceptsDocuments: true});
        drop.directoryReceiver = {acceptsDirectories: () => true};
        drop.moduleDrop = (point, files, context) => { received = context; return true; };
        for (const [keys, wireAction] of [[Qt.NoModifier, Qt.CopyAction], [Qt.ShiftModifier, Qt.MoveAction],
            [Qt.ControlModifier, Qt.CopyAction], [Qt.ControlModifier | Qt.ShiftModifier, Qt.CopyAction]]) {
            verify(drop.begin(urls, folder));
            modifiers = keys;
            // Even after the shortcut dwell, an explicit transfer remains possible.
            drop.folderInsertion = keys !== Qt.NoModifier;
            compare(drop.actionAt(folder, offered), wireAction);
            verify(drop.commit(urls, folder, offered));
            compare(received.modifiers, keys);
            compare(received.supported, offered);
        }
        modifiers = Qt.ShiftModifier;
        verify(drop.begin(urls, folder));
        compare(drop.actionAt(folder, Qt.CopyAction), Qt.IgnoreAction);
        verify(!drop.commit(urls, folder, Qt.CopyAction));
        modifiers = Qt.NoModifier;
        verify(drop.begin(urls, folder));
        compare(drop.actionAt(folder, Qt.MoveAction), Qt.IgnoreAction);
    }
    function test_desktopFileAndMenuLauncherOnFolder() {
        const drop = createTemporaryObject(dropComponent, test);
        const point = Qt.point(220, 40), urls = [testLauncherUrls[0]];
        drop.moduleEntryAt = () => ({fileTransfer: true, acceptsDocuments: true});
        let transfers = 0;
        drop.moduleDrop = () => { ++transfers; return true; };
        verify(drop.begin(urls, point));
        compare(drop.preview, null);
        verify(drop.commit(urls, point));
        compare(transfers, 1);
        verify(drop.begin(urls, point, false, true));
        verify(drop.commit(urls, point));
        compare(transfers, 1);
        compare(fakeSource.pins, ["applications:First.desktop"]);
    }
    function test_directoryRouting() {
        const drop = createTemporaryObject(dropComponent, test);
        let added = 0, copied = 0;
        let enabled = true;
        drop.directoryReceiver = {acceptsDirectories: () => enabled,
                                  dropDirectories: urls => { ++added; return true; }};
        drop.moduleDrop = (point, urls) => {
            if (point.x < 200) return undefined;
            ++copied;
            return true;
        };
        function send(urls, x) {
            const point = Qt.point(x, 40);
            verify(testEnvironment.externalDrag(drop, point, urls, 0));
            verify(testEnvironment.externalDrag(drop, point, urls, 2));
        }
        send(["file:///tmp"], 40);
        compare(added, 1);
        compare(fakeTasks.opens, 0);
        send(["file:///tmp"], 220);
        compare(copied, 1);
        compare(added, 1);
        send(["file:///tmp/test.txt"], 40);
        compare(fakeTasks.opens, 1);
        send(["file:///tmp", "file:///tmp/test.txt"], 40);
        compare(fakeTasks.opens, 2);
        enabled = false;
        send(["file:///tmp"], 40);
        compare(fakeTasks.opens, 3);
        compare(added, 1);
    }
    function test_folderInsertionDwell() {
        const drop = createTemporaryObject(dropComponent, test);
        let inserted = null, copies = 0;
        drop.directoryReceiver = {acceptsDirectories: () => true,
            insertDirectories: (module, before, urls) => { inserted = before; return true; }};
        drop.insertionAt = point => ({row: point.x < 150 ? 1 : 2, moduleId: "folders",
                                      before: point.x < 150 ? "B" : ""});
        drop.moduleDrop = () => { ++copies; return true; };
        const urls = ["file:///tmp"], app = Qt.point(20, 40), folder = Qt.point(100, 40), end = Qt.point(220, 40);
        function drag(point, type) { return testEnvironment.externalDrag(drop, point, urls, type); }

        verify(drag(app, 0));
        wait(1300);
        verify(drag(folder, 1));
        compare(drop.preview, null);
        // Moving to a different icon does not restart the dock-wide timer.
        tryCompare(drop, "folderInsertion", true, 1400);
        compare(drop.preview.before, "B");
        verify(drag(end, 1));
        compare(drop.preview.before, "");
        verify(drag(end, 2));
        compare(inserted, "");
        compare(copies, 0);
        verify(!drop.folderInsertion);

        verify(drag(folder, 0));
        tryCompare(drop, "folderInsertion", true, 3000);
        drag(folder, 3);
        verify(!drop.folderInsertion);
        verify(drag(folder, 0));
        verify(drag(folder, 2));
        compare(copies, 1);
        compare(drop.preview, null);
    }
    function test_nativeDragEventDelivery() {
        const drop = createTemporaryObject(dropComponent, test);
        const urls = ["file:///tmp/document.txt"];
        verify(testEnvironment.externalDrag(drop, Qt.point(40, 40), urls, 0));
        compare(drop.containsDrag, true);
        compare(drop.kind, "documents");
        verify(testEnvironment.externalDrag(drop, Qt.point(60, 60), urls, 1));
        verify(testEnvironment.externalDrag(drop, Qt.point(60, 60), urls, 2));
        compare(fakeTasks.opens, 1);
        compare(drop.containsDrag, false);
        verify(!fakeTarget.valid);
        verify(testEnvironment.externalDrag(drop, Qt.point(40, 40), urls, 0));
        testEnvironment.externalDrag(drop, Qt.point(40, 40), urls, 3);
        compare(drop.containsDrag, false);
        compare(drop.kind, "");
    }
    function test_insertionAllEdges() {
        const saved = JSON.parse(JSON.stringify(dockSettings.values));
        const component = Qt.createComponent("qrc:/qml/Main.qml");
        compare(component.status, Component.Ready, component.errorString());
        const dock = createTemporaryObject(component, test);
        try {
            dockSettings.saveLaunchers(["applications:First.desktop", "applications:Second.desktop"]);
            const source = findChild(dock, "taskSourceLoader");
            source.source = Qt.resolvedUrl("LaunchingTasks.qml");
            tryCompare(source, "status", Loader.Ready);
            source.item.tasks.setProperty(0, "LauncherUrl", "applications:First.desktop");
            source.item.tasks.setProperty(1, "LauncherUrl", "applications:Second.desktop");
            const area = findChild(dock, "externalDrop");
            area.kind = "applications";
            area.launchers = ["applications:Third.desktop"];
            source.item.tasks.setProperty(0, "IsLauncher", true);
            source.item.tasks.setProperty(1, "IsLauncher", true);
            for (let edge = 0; edge < 4; ++edge) {
                testEnvironment.setEdge(edge);
                wait(30);
                const icon = findChild(dock, "icon0");
                const center = icon.mapToItem(dock, icon.width / 2, icon.height / 2);
                const before = Qt.point(center.x - (edge < 2 ? 2 : 0), center.y - (edge >= 2 ? 2 : 0));
                const after = Qt.point(center.x + (edge < 2 ? 2 : 0), center.y + (edge >= 2 ? 2 : 0));
                compare(area.insertionAt(before, "applications").before, "applications:First.desktop");
                compare(area.insertionAt(after, "applications").before, "applications:Second.desktop");
                // The center waits for grouping at normal spacing. Only the seam opens a gap.
                area.locate(after);
                compare(area.stackTarget, findChild(dock, "task0"));
                compare(dock.insertionRow, -1);
                const next = findChild(dock, "icon1");
                const other = next.mapToItem(dock, next.width / 2, next.height / 2);
                area.locate(Qt.point((center.x + other.x)/2, (center.y + other.y)/2));
                compare(area.stackTarget, null);
                compare(dock.insertionRow, 1);
                tryVerify(() => dock.insertionSpace >= dock.base);
                const left = findChild(dock, "task0"), right = findChild(dock, "task1");
                tryVerify(() => right.mapToItem(left, 0, 0).x - left.width >= dock.base);
                area.clear();
                compare(dock.insertionRow, -1);
                area.kind = "applications";
                area.launchers = ["applications:Third.desktop"];
            }
            testEnvironment.setEdge(0);
            dockSettings.saveLaunchers(["applications:First.desktop"]);
            wait(80);
            const icon = findChild(dock, "icon0");
            const center = icon.mapToItem(dock, icon.width/2, icon.height/2);
            const urls = [testLauncherUrls[1]];
            verify(area.begin(urls, center));
            compare(dock.insertionRow, -1);
            verify(!area.commit(urls, center)); // An early release adds no pin.
            compare(dockSettings.values.launchers.length, 1);
            verify(area.begin(urls, center));
            tryCompare(dock, "groupReady", true, 1800);
            verify(area.commit(urls, center));
            compare(dockSettings.values.launcherStacks[0].members, ["applications:First.desktop", "applications:Second.desktop"]);
            compare(dockSettings.values.launchers.length, 2);
        } finally { dockSettings.apply(saved); }
    }
    function test_catalogAndCanonicalIdentity() {
        const apps = launcherResolver.applications();
        verify(apps.some(app => app.url === "applications:First.desktop"));
        compare(launcherResolver.launcher(testLauncherUrls[0]), "applications:First.desktop");
        compare(launcherResolver.launcher("applications:Missing.desktop"), "");
        compare(launcherResolver.launcher("file:///tmp/untrusted.desktop"), "");
        compare(launcherResolver.insert([testLauncherUrls[0]], ["applications:First.desktop"], "").length, 1);
        compare(launcherResolver.insert([testLauncherUrls[1]], [testLauncherUrls[0]], testLauncherUrls[1])[0], "applications:First.desktop");
        compare(launcherResolver.classify([testLauncherUrls[0], "file:///tmp/file.txt"]).kind, undefined);
        compare(launcherResolver.classify(["javascript:alert(1)"]).kind, undefined);
    }
    function test_installedLauncherChanges() {
        const url = "applications:AddedDuringTest.desktop";
        compare(launcherResolver.launcher(url), "");
        verify(testEnvironment.setExtraLauncher(true));
        try {
            tryVerify(() => launcherResolver.launcher(url) === url);
            compare(launcherResolver.insert([testLauncherUrls[0]], [url, testLauncherUrls[1], url,
                "applications:First.desktop", "applications:Second.desktop"], "applications:First.desktop"),
                [url, "applications:Second.desktop", testLauncherUrls[0]]);
        } finally {
            verify(testEnvironment.setExtraLauncher(false));
        }
        tryVerify(() => launcherResolver.launcher(url) === "");
    }
    function test_documentTargetAndDwellCancellation() {
        const drop = createTemporaryObject(dropComponent, test);
        verify(drop.begin(["file:///tmp/document.txt"], Qt.point(40, 40)));
        wait(700);
        compare(fakeTasks.activations, 1);
        verify(drop.commit(["file:///tmp/document.txt"], Qt.point(40, 40)));
        compare(fakeTasks.opens, 1);
        verify(!fakeTarget.valid);
        verify(drop.begin(["file:///tmp/document.txt"], Qt.point(40, 40)));
        fakeTarget.valid = false; // Window disappeared before deferred activation/drop.
        wait(700);
        compare(fakeTasks.activations, 1);
        verify(!drop.commit(["file:///tmp/document.txt"], Qt.point(40, 40)));
        compare(fakeTasks.opens, 1);
        verify(drop.begin(["file:///tmp/document.txt"], Qt.point(40, 40)));
        drop.clear(); wait(700);
        compare(fakeTasks.activations, 1);
    }
    function test_groupDwellOnlyOpensChooser() {
        const drop = createTemporaryObject(dropComponent, test);
        let group = -1;
        drop.groupHovered.connect(row => group = row);
        fakeTarget.group = true;
        verify(drop.begin(["file:///tmp/document.txt"], Qt.point(40, 40)));
        tryVerify(() => group === 0);
        compare(fakeTasks.activations, 0);
        verify(drop.commit(["file:///tmp/document.txt"], Qt.point(40, 40)));
        compare(fakeTasks.opens, 1);
    }
    function test_pinAndRejectMixedPayload() {
        const drop = createTemporaryObject(dropComponent, test);
        verify(drop.begin([testLauncherUrls[0]], Qt.point(40, 40)));
        verify(drop.commit([testLauncherUrls[0]], Qt.point(40, 40)));
        compare(fakeSource.pins[0], "applications:First.desktop");
        compare(fakeSource.before, "applications:Second.desktop");
        compare(fakeTasks.opens, 0);
        verify(!drop.begin(["file:///tmp/unknown.desktop"], Qt.point(40, 40)));
        verify(drop.begin(["file:///tmp/document.txt"], Qt.point(40, 40)));
        verify(!drop.commit([testLauncherUrls[0]], Qt.point(40, 40)));
    }
    function test_chooserSearch() {
        const c = Qt.createComponent("qrc:/qml/ApplicationChooser.qml");
        compare(c.status, Component.Ready, c.errorString());
        const chooser = createTemporaryObject(c, test);
        verify(chooser !== null);
        chooser.applications = launcherResolver.applications();
        const search = findChild(chooser, "applicationSearch");
        verify(search !== null);
        search.text = "First";
        verify(chooser.matches.length > 0);
        verify(chooser.matches.every(app => (app.name + app.description + app.url).toLowerCase().includes("first")));
        search.text = "no-such-app-78543";
        compare(chooser.matches.length, 0);
    }
}
