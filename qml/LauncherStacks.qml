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
        const pos = tasks?.tasks.launcherPosition?.(url) ?? -1;
        return pos >= 0 ? pins[pos] || "" : "";
    }
    function nextId() {
        let n = 1;
        while (find("stack-" + n)) ++n;
        return "stack-" + n;
    }
    function categoryMembers(urls) {
        const existing = settings.values.launchers;
        return launcherResolver.insert(existing, urls, "").slice(existing.length);
    }
    function createCategory(name, urls) {
        const members = categoryMembers(urls);
        if (!members.length) return false;
        const group = {id: nextId(), name, members, keepSingle: members.length === 1};
        return settings.apply({launchers: [...settings.values.launchers, ...members], launcherStacks: [...stacks, group]});
    }
    // A group's native pins can be interleaved with unrelated launchers.
    // Replace the visible anchor in one settings transaction.
    function releaseGroup(id, unpin) {
        const group = find(id);
        if (!group) return false;
        const pins = [];
        for (const url of settings.values.launchers) {
            if (!unpin && url === group.anchor) pins.push(...group.members);
            if (!group.members.includes(url)) pins.push(url);
        }
        return settings.apply({launchers: pins, launcherStacks: stacks.filter(s => s.id !== id)});
    }
    function moveGroup(id, target, after) {
        const group = find(id);
        const destination = pin(target);
        if (!group || !destination || group.members.includes(destination)) return false;
        const pins = settings.values.launchers.filter(url => !group.members.includes(url));
        const position = pins.indexOf(destination);
        if (position < 0) return false;
        pins.splice(position + (after ? 1 : 0), 0, ...group.members);
        return settings.apply({launchers: pins});
    }
    function combine(source, target, targetId, incoming = false) {
        const existing = settings.values.launchers;
        const b = pin(target);
        if (!b) return false;
        // Publish the native pin and its membership together. Cancelled drags
        // never add a pin, and dropping into a group keeps its original anchor.
        const pins = incoming ? launcherResolver.insert(existing, [source], "") : existing;
        const a = pin(source) || (incoming && pins.includes(source) ? source : "");
        if (!a || a === b || stacks.some(s => s.members.includes(a))) return false;
        let groups;
        if (targetId) {
            const dest = find(targetId);
            if (!dest?.members.includes(b)) return false;
            groups = stacks.map(s => s.id === targetId ? Object.assign({}, s, {members: [...s.members, a]}) : s);
        } else {
            if (stacks.some(s => s.members.includes(b))) return false;
            groups = [...stacks, {id: nextId(), name: "", members: [b, a]}];
        }
        return settings.apply({launchers: pins, launcherStacks: groups});
    }
    function change(id, values) {
        if (!find(id)) return false;
        return settings.apply({launcherStacks: stacks.map(s => s.id === id ? Object.assign({},s,values) : s)});
    }
    function extract(id, member, before, unpin = false) {
        const group = find(id);
        if (!group?.members.includes(member)) return false;
        const members = group.members.filter(m => m !== member);
        const anchor = group.anchor || group.members[0];
        const nextAnchor = anchor === member ? members[0] : anchor;
        const groups = stacks.map(s => s.id === id ? Object.assign({}, s, {members, anchor: nextAnchor}) : s);
        const target = before ? pin(before) : "";
        let pins = settings.values.launchers.slice();
        // Keep the surviving group at its original slot, even when its
        // anchor is the member being dragged and its other pins are far away.
        if (anchor === member && nextAnchor) {
            pins = pins.filter(p => p !== nextAnchor);
            pins[pins.indexOf(member)] = nextAnchor;
        } else {
            pins = pins.filter(p => p !== member);
        }
        if (!unpin) {
            const index = pins.indexOf(target === member ? nextAnchor : target);
            pins.splice(index < 0 ? pins.length : index, 0, member);
        }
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
