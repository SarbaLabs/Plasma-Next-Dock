# Dock module API 1

A package is a directory of editable files. The core discovers packages once at
process startup and creates an independent provider for each dock that enables
one. Configure → Modules places each provider and the pinned launcher block
in the user's chosen order across three zones.
The inspection command also works for generic modules, such as the counter.

## Try the example

From the source checkout, with the new dock installed:

```sh
modules="${XDG_DATA_HOME:-$HOME/.local/share}/plasma-next-dock/modules"
mkdir -p "$modules"
cp -R examples/modules/org.example.counter "$modules/"
~/.local/bin/plasma-next-dock --list-modules
~/.local/bin/plasma-next-dock --inspect-module org.example.counter
```

Listing reads manifests only. Inspection runs the selected module with default
settings, prints its initial entries as JSON, and exits (nonzero on load failure).
Run again after editing its icon in Main.qml. To uninstall, move the package out
of the modules directory. Restart running docks after installing, replacing or
removing a package. Compatible updates require no core rebuild.

System packages use `plasma-next-dock/modules/<id>/` under an XDG data root
such as `/usr/share`. User data wins over system data, followed by the order in
`XDG_DATA_DIRS`. The first directory with a given ID claims it even if broken.
Removing an override restores the next copy on restart.

## Manifest and files

Use a stable lowercase ID with alphanumeric segments separated by dots or
hyphens. The directory name must match the manifest ID. Required files are
`metadata.json` and `Main.qml`. For example:

```json
{
  "id": "org.example.counter",
  "name": "Counter",
  "description": "A resettable counter",
  "version": "1.0",
  "apiVersion": 1,
  "nameTranslations": {"fr": "Compteur"},
  "descriptionTranslations": {"fr": "Un compteur réinitialisable"}
}
```

The version string belongs to the module author. The integer API version must
match a supported major exactly. For incompatible future contracts, publish the
new API version with the corresponding implementation. Default name and
description strings are required and act as localization fallbacks.

## Provider and entries

Import `org.sarbalabs.nextdock.modules 1.0` and use `DockModule` as the root
of Main.qml. See the [working counter](../examples/modules/org.example.counter/Main.qml).
Bind its `entries` list to the module's state. A change emits a notification.
When updating a JavaScript array imperatively, assign a new array to notify Qt.
Publish an empty list when temporarily unavailable. Use event notifications for
device, filesystem or service changes.

| Entry field | Meaning |
| --- | --- |
| id | Stable non-empty string, unique within this module |
| name, icon | Display name and KDE theme icon name (both required) |
| enabled | Optional boolean, defaults to true |
| actions | Optional list of menu descriptors |

The host adds the package ID as `moduleId`. The pair identifies an entry even
when a row moves. Handle a primary click with `onActivated: entryId => …`.
Each context action has a unique string `id`, a `text` label and optional
`enabled` flag. Use `children` for a submenu. Handle a selectable action with
`onActionTriggered: (entryId, actionId) => …`. The host resolves current IDs
and enabled states before dispatch. It owns native menus and their permanent
Configure and Quit actions. Providers supply data, never dock geometry.

## Per-dock configuration

`enabledModules` is an ordered string list in a dock profile. Existing profiles gain the official unpinned task module on upgrade. Other
modules remain opt-in. Each provider receives only its own map from the
profile's `moduleSettings`, keyed by module ID, as `configuration` before QML
completion. Use bindings and defaults (the counter accepts a `label` string).
A host-side settings change updates the running provider. Treat this input as
read-only; changes made to the provider's copy do not persist. Optionally ship a
`Settings.qml` beside Main.qml. Declare a Window or ApplicationWindow with a writable
`configuration` property and an `edited(var options)` signal. Pass only the preferences that changed.
The host merges top-level keys into the module’s current configuration for that
dock. A supplied list or nested object replaces the previous value of that key.
The host opens the window on demand from the context menu of a task contributed by the module.

To try the counter, restart after installing the example and enable it in **Modules**.
The gear opens a package’s settings even if it is disabled or has no visible entries.
The effects button opens **Module appearance**, also available from the entry’s
context menu. The host reserves two boolean keys in the module’s configuration:
`dockHoverEnabled` controls hover magnification and lift together, and
`dockIndicatorsEnabled` controls dock indicators. Both default to true.
The pinned block always uses the dock-wide settings. Mount status dots remain
visible on removable media with either setting.

Each profile persists the physical block order in the left, center and right
lists of `moduleZones`. The disabled list records which modules are switched
off without losing their position. New packages appear disabled in the last
zone. The host derives `enabledModules` in physical order, excluding the
built-in pinned block and user-added separators. Package settings and
placement survive temporary package removal. Older profiles retain the visible
order of their active modules when the original right-hand list is migrated.

## Folder shortcuts and provider actions

The [Folders package](../modules/org.sarbalabs.folders) is opt-in and starts empty.
Its QML files manage ordering and per-shortcut overrides. A small native plugin
ships alongside them for desktop file metadata, filesystem notifications, the
KDE icon chooser and KIO jobs. Theme names and local icon files are supported.
The package only reads a folder’s `.directory`. Restoring an icon clears the
override and reads the current folder icon again.

Providers can emit `preferencesEdited(changes)` to persist their own per-dock
preferences from context actions. This uses the same top-level merge as the
settings window. To handle document drops, set `acceptsDocuments: true` on
each eligible entry and implement `onDocumentsDropped: (entryId, urls) => …`.
The host dispatches the validated URLs to the current entry at drop time.
Entries can set `fileTransfer: true` to receive an optional third argument containing the negotiated source actions (`supported`), keyboard modifiers, popup parent window and global drop position. Folders uses these to offer a transfer menu and handles explicit Move, Copy and Link requests with KIO and file undo support. Providers may also
set `acceptsDirectoryDrops` and handle `onDirectoriesDropped` to receive
dock-wide drops containing only local directories. During the first two seconds an explicit
document target takes precedence. After two seconds anywhere on the dock, the
drag inserts shortcuts until it leaves the dock or ends. Holding a transfer modifier over a folder still targets that directory. Reorderable directory
entries open an insertion space as the pointer passes their centers.
The second argument to `onDirectoriesDropped(urls, beforeId)` identifies the
entry after the space; an empty ID appends. Empty or automatically sorted
receivers still accept dock-wide drops. The first enabled receiver in dock
order handles an unpositioned insertion.

Providers can set `reorderable` on entries and handle
`onMoveRequested(entryId, destinationId)` for internal reordering. Both IDs
belong to that provider. Folders shares the saved order with its editor.

## Trash and local file moves

The [Trash package](../modules/org.sarbalabs.trash) contributes one persistent
entry. KIO lists the shared `trash:/` location and reports additions and removals,
including hidden items. The package selects a theme icon and delegates opening,
trashing, emptying, confirmations and errors to KDE.

For internal drags, an entry may set `trashDropAction` to the ID of an action.
On drop, the host dispatches it to the source module if the entry and the
matching action are still enabled. For removable media the Trash icon switches
to `media-eject`. Application and folder shortcuts use the drag-out gesture.

A module entry can declare `localFileMove: true` alongside `acceptsDocuments`.
The dock negotiates a move for that entry only when the source offers a move and
supplies exclusively local file URLs. This also lets the module receive a local
desktop file as data. Document opening, folder transfers and launcher pinning on
other targets retain their existing actions.

## Removable media

The [Removable media package](../modules/org.sarbalabs.usb) retains its original
ID, `org.sarbalabs.usb`, so existing profiles keep their settings and placement.
It observes the KDE Places model and Solid optical-disc notifications.
It resolves each volume's Solid drive ancestor to identify USB drives, removable media and optical drives. Each
module instance presents the shared observer's volumes in its own dock.
Operations resolve a current volume identifier at dispatch. A pending open
after mount belongs to a persistent model index and runs only on success.
The last disabled instance releases the observer.

KDE handles filesystem operations and reports busy-device errors. On Linux
the package also reads the UDisks2 drive's power-off and eject capabilities
asynchronously. Powering off a drive requires all its volumes to be unmounted. For an optical disc in Places, the context menu also offers KDE’s native eject action while mounted. KDE handles the unmount before requesting ejection.
Dropping a mounted volume on Trash unmounts just that volume. A separate drag
from an unmounted volume requests safe removal of its drive if supported and
available. A red cross on the eject symbol marks an unavailable action.
UDisks performs its own in-use and authorization checks.

Attached ISO 9660 and UDF images can expose their filesystem on a loop device
or one of its partitions. **Eject** unmounts the selected filesystem if needed,
then calls UDisks2 `Loop.Delete` on the backing loop device. Another mounted
partition on that loop prevents detachment. The image file stays on disk.

## Module popups

An entry with `popup: true` opens its installed package’s `Popup.qml`.
The dock anchors the popup at the selected entry, loads its content on demand
and owns the background and transient window. The content is a Qt Quick Item
with a `configuration` property and `edited(var changes)` and `dismiss()`
signals. Preferences are merged into the selected profile. An entry can set
`preferredPopupWidth` in logical pixels for the initial size. An optional
`launcherActions` property on the popup receives the current dock's
`pinned(url)` and `togglePinned(url)` methods.
The [Applications menu](../modules/org.sarbalabs.appmenu) browses KService
groups and launches applications via KIO. When the module loads, it records
visible desktop IDs in the dock's XDG state file `plasma-next-dock-appmenu`.
Existing applications start unmarked unless Plasma already flags them as new.
An accent dot marks each new application and its ancestor categories for up
to three calendar days. Launching the application clears the dot. Launches
outside the menu depend on usage notifications from KDE Activity Manager.
The dock reads Kicker state without changing it.

On the first nonblank search
it loads the public KF6 KRunner ResultsModel. The system configuration supplies
enabled search providers and favorite priorities. The menu keeps typed terms
out of KRunner history. Clearing the field releases the search model.
Session actions use the
Plasma Workspace sessions QML plugin available on both supported Plasma
baselines. Its private import is confined to SessionBar.qml.

## Native task entries

The [unpinned applications package](../modules/org.sarbalabs.unpinned) uses
`TaskModule`, an API 1 specialization of `DockModule`. Its read-only
`candidates` list contains the current unpinned task identities, application
name, title, icon, last activation in milliseconds, desktop position and activity
label. Task IDs are opaque and valid for the lifetime of the native model item.
Publish a candidate ID as `taskRef` on an entry to reuse its existing native
task delegate, including group previews, menus, badges and action targeting.
Pinned membership and window avoidance are owned by the core. A task can occupy
only one visible slot. An empty or disabled provider contributes no slots.

The package's Settings.qml receives its per-profile `configuration` and emits
`edited(options)`. The context menu on a task contributed by the module opens the package’s own settings window. Its selector saves immediately.
The four orders are name, recent activation, virtual desktop and activity.
Old automatic sort preferences initialize the module; old manual order becomes
alphabetical. Moving the block preserves its sort preference.

## Errors and trust

Inspect diagnostics on standard error. Invalid manifests, unsupported API
versions and missing components are skipped. Enabled providers with QML load
errors or the wrong root type are skipped independently. Duplicate or incomplete
entries are ignored. Disabling a module destroys its per-dock instance.

Install third-party modules only from sources you trust. Their code runs in the
dock process with your user's privileges. The provider engine omits the dock's
private QML context; it is not a sandbox. If a broken module crashes the dock,
move its directory out of the search path and restart the dock.
