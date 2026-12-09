// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest

TestCase {
    id: test
    name: "InternalTrashDrop"
    when: windowShown
    width: 800; height: 300
    visible: true
    property string dispatched: ""
    Loader {
        id: dock
        property var dockModules: ({
            entries: [{moduleId: "org.sarbalabs.trash"}],
            trigger: (module, id, action) => { test.dispatched = action; }
        })
        source: "qrc:/qml/Main.qml"
    }
    Component {
        id: fixture
        Item {
            property alias tasks: rows
            function pinned(url) { return true; }
            function togglePinned(url) { test.dispatched = "unpin"; }
            ListModel { id: rows; dynamicRoles: true }
        }
    }
    function test_releaseOnTrash_data() {
        return [
            {tag: "pinned application", module: "", action: "", expected: ""},
            {tag: "folder shortcut", module: "org.sarbalabs.folders", action: "remove", expected: ""},
            {tag: "mounted medium", module: "org.sarbalabs.usb", action: "unmount", expected: "unmount"},
            {tag: "ejectable medium", module: "org.sarbalabs.usb", action: "remove", expected: "remove"}
        ];
    }
    function test_releaseOnTrash(data) {
        const panel = dock.item;
        const source = findChild(panel, "taskSourceLoader");
        source.source = "";
        source.sourceComponent = fixture;
        tryCompare(source, "status", Loader.Ready);
        const entry = {id: "source", moduleId: data.module, icon: "folder",
                       actions: [{id: data.action}], trashDropAction: data.action};
        const trash = {id: "trash", moduleId: "org.sarbalabs.trash", icon: "user-trash"};
        try {
            source.item.tasks.append({dockBlock: data.module || "#pinned", IsLauncher: !data.module,
                LauncherUrl: data.module ? "" : "applications:sample.desktop", moduleEntry: data.module ? entry : null});
            source.item.tasks.append({dockBlock: trash.moduleId, moduleEntry: trash});
            tryCompare(panel, "layoutCount", 2);
            const icon = findChild(panel, "icon1");
            const point = icon.mapToItem(panel, icon.width / 2, icon.height / 2);
            compare(panel.trashAt(point), 1);
            panel.dragIndex = 0;
            panel.dragDestination = 0;
            panel.draggedLauncher = data.module ? "" : "applications:sample.desktop";
            panel.draggedModuleEntry = data.module ? entry : null;
            compare(panel.trashAction, data.expected);
            test.dispatched = "";
            panel.finishDrag(true, point);
            compare(test.dispatched, data.expected);
        } finally {
            panel.finishDrag();
            source.source = "qrc:/qml/DemoTasks.qml";
            tryCompare(source, "status", Loader.Ready);
        }
    }
}
