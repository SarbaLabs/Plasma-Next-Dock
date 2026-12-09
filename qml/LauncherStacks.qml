// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

QtObject {
    id: store
    required property var settings
    required property var tasks
    required property var rows
    readonly property var stacks: settings.values.launcherStacks || []
    function find(id) { return stacks.find(s => s.id === id); }
    function pin(url) {
        const pins = settings.values.launchers;
        if (pins.includes(url)) return url;
        const pos = tasks?.tasks.launcherPosition(url) ?? -1;
        return pos >= 0 ? pins[pos] || "" : "";
    }
    function combine(source, target, targetId) {
        const a = pin(source), b = pin(target);
        if (!a || !b || a === b || stacks.some(s => s.members.includes(a))) return false;
        const dest = find(targetId);
        if (dest) return change(dest.id, {members: [...dest.members, a]});
        if (stacks.some(s => s.members.includes(b))) return false;
        // IDs survive renames, reordering, and removal of the original two launchers.
        let n = 1;
        while (find("stack-" + n)) ++n;
        return settings.apply({launcherStacks: [...stacks, {id: "stack-" + n, name: "", members: [b,a]}]});
    }
    function change(id, values) {
        if (!find(id)) return false;
        return settings.apply({launcherStacks: stacks.map(s => s.id === id ? Object.assign({},s,values) : s)});
    }
    function extract(id, member, before) {
        const group = find(id);
        if (!group?.members.includes(member)) return false;
        const members = group.members.filter(m => m !== member);
        const groups = stacks.map(s => s.id === id ? Object.assign({},s,{members}) : s);
        const pins = settings.values.launchers.filter(p => p !== member);
        const index = pins.indexOf(pin(before));
        pins.splice(index < 0 ? pins.length : index, 0, member);
        return settings.apply({launcherStacks: groups, launchers: pins});
    }
    function activate(member) {
        const row = rows.launcherRow(member);
        if (row >= 0) tasks.activate(row);
    }
    function openFiles(member, urls) {
        const row = rows.launcherRow(member);
        if (row < 0 || !urls.length) return false;
        tasks.tasks.requestOpenUrls(tasks.tasks.makeModelIndex(row), urls);
        return true;
    }
}
