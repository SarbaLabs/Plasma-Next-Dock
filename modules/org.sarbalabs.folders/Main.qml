// SPDX-License-Identifier: GPL-2.0-or-later
import QtQml
import org.sarbalabs.nextdock.modules 1.0

DockModule {
    id: provider
    readonly property Folders folders: Folders {
        configuration: provider.configuration
        onEdited: options => provider.preferencesEdited(options)
    }
    entries: folders.rows.map(row => ({
        id: row.url, popup: row.available, view: row.view, name: row.name, icon: row.icon, acceptsDocuments: row.available, fileTransfer: true, reorderable: folders.manual,
        actions: [
            {id: "open", text: i18n("Open folder"), enabled: row.available},
            {text: i18n("View contents as"), children: folders.views.map(v => ({id: "view-" + v.id, text: v.text, checked: row.view === v.id}))},
            {id: "icon", text: i18n("Choose an icon…")},
            {id: "reset", text: i18n("Restore original icon"), enabled: row.custom},
            {id: "remove", text: i18n("Remove folder shortcut")}
        ]
    }))
    acceptsDirectoryDrops: true
    onMoveRequested: (entryId, destinationId) => folders.move(entryId, folders.shortcuts.findIndex(item => item.url === destinationId))
    onDirectoriesDropped: (urls, beforeId) => folders.add(urls, beforeId)
    onActivated: entryId => folders.open(entryId)
    onDocumentsDropped: (entryId, urls, context) => folders.dropFiles(urls, entryId, context)
    onActionTriggered: (entryId, actionId) => {
        const row = folders.rows.find(item => item.url === entryId);
        if (!row) return;
        if (actionId.startsWith("view-")) folders.updateShortcut(entryId, {view: actionId.slice(5)});
        else if (actionId === "icon") folders.chooseIcon(entryId, row.icon);
        else if (actionId === "reset") folders.setIcon(entryId, "");
        else if (actionId === "remove") folders.remove(entryId);
        else if (actionId === "open") folders.open(entryId);
    }
}
