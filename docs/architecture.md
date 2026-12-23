# Standalone host architecture

## Decision

Plasma Next Dock owns a Qt Quick surface with the layer-shell role. It does not
borrow a transparent Plasma panel or elevate the desktop containment. The host
uses LayerShellQt and KWin's existing compositor interfaces.

Three geometries have different responsibilities:

1. **Canvas:** accommodates the maximum magnified icon height and task strip.
2. **Input region:** rounded capsule plus a continuous hover band across the visible task strip extending to the physical edge,
   intersected with canvas bounds. Transparent margins do not receive pointer input
   under Qt Wayland's QWindow mask implementation.
3. **Dodge region:** Centered layout tests the rounded capsule in output coordinates.
   Free layout tests the aligned resting span of the dock, using the same
   depth supplied to the exclusive-zone surface. Hover keeps the dock visible.

The canvas stays fixed during hover for a given task count. The task row and
compact capsule follow magnification within that space. Only overflowing
application blocks scroll. All geometry uses logical coordinates and accounts
for negative output origins.

## Components

- `src/main.cpp`: validated CLI, screen selection, single live-instance lock,
  LayerShellQt setup and resource-backed QML. The surface uses LayerTop, no keyboard
  focus, and exclusive zone -1: anchored to the output. Always-visible mode adds a transparent, input-free layer surface with a positive exclusive zone on the same output. When a Plasma panel already reserves the same edge on the same output, the dock requests only the remaining thickness. Its single edge anchor keeps the reservation independent of corner alignment and hover animations.
- `src/geometry.*`: pure geometry functions for placement, rounded contact and input.
- `src/controller.cpp` coalesces collision checks. Changes to geometry, window
  membership and minimized state matter. Changes to a title or the hover glow
  leave window detection alone. `src/controllerpopup.cpp` handles the popup
  surfaces, including their input masks and the Qt 6.8 resize workaround.
- `src/screenedge.cpp` wraps the protocol generated from plasma-wayland-protocols.
  When CMake finds `Plasma::KWaylandClient`, it gets the current Wayland surface
  through [KWayland Surface::fromWindow](https://github.com/KDE/kwayland/blob/master/src/client/surface.h).
  Builds without that development target use the Qt private adapter. Hide and
  teardown release the edge object. A new surface requires a fresh lookup.
- `qml/LiveTasks.qml`: a presentation TasksModel with configurable grouping and
  sorting, plus an ungrouped collision model filtered by desktop and activity.
  Activation stays in KDE's model.
- `src/taskroles.h` indexes the roles each model supplies. Native menus and
  previews track persistent indexes and refresh on changes to their own row
  or its children. A layout change can move the target while a popup is open.
- `qml/DemoTasks.qml`: inert fixture; it never launches apps or changes window state.
- `qml/Main.qml` maps the pointer once into the layout's coordinate system,
  then uses the published slot positions and each viewport's scroll offset.
  Drag translations still need live coordinates. `qml/MinimizeTargets.qml`
  publishes the unrotated target rectangles for windows and stacks.
- `qml/CapsuleGlow.qml` follows the shared capsule path. Its provenance is
  recorded in [the license notes](licensing.md).

## Hide and reveal lifecycle

The controller requests hiding only when a relevant non-minimized window overlaps
the capsule, dodge is enabled, the edge extension exists, and neither hover nor the
short leave grace period inhibits hiding. If the extension is missing, the controller
keeps the surface visible. Repeated equal requests do not send protocol operations.

The adapter creates the edge object only after the layer surface exists/exposes.
It sends `activate` to hide through KWin; it never calls QWindow::hide for avoidance.
KWin reveals the surface on edge activation. Pointer entry then clears the request
with `deactivate`; a later leave can re-arm it if overlap remains. The protocol does
not provide a visible-state event, so `hideRequested` is policy intent, **not proof
that the compositor currently hides the surface**. Lifecycle behavior needs real
KWin tests, including reveal without immediately entering the capsule.

Native screen-edge reservation uses the surface extent, not a custom capsule
segment. This remains a documented recall-span limitation, distinct from premature
hiding, which the separate collision region addresses.

## Isolation and maintenance

Installation defaults to ~/.local and uses the unique executable/desktop ID
`plasma-next-dock` / `org.sarbalabs.PlasmaNextDock`. Optional login startup uses a user-owned XDG autostart symlink targeting the
installed KDE desktop entry template. The settings window reads the link state
each time it opens. Login and manual launches share the live instance lock.
DockProfiles owns a DockSettings object per saved dock. Dock 1 uses the existing
flat INI keys, additional docks use numbered groups in the same file, and the
collection stores their order. One application lock and one login entry cover
the whole collection. Each visible dock has its own host, QML engine, task models,
controller and native screen-edge object. Explicit assignments use the Qt output
name. Disconnecting a monitor retires its surfaces and retains the assignments.
If all assignments are unavailable, the first dock temporarily appears on the
primary screen so the configuration window stays reachable.

The KDE screen-edge and task-manager APIs are desktop integration interfaces,
not a promise of cross-compositor or indefinite binary compatibility. In particular,
Qt private headers require rebuilding against the installed Qt version. Missing
runtime QML modules fail visibly rather than silently producing an empty dock.

The application menu resolves [SessionManagement](https://github.com/KDE/plasma-workspace/blob/master/libkworkspace/sessionmanagement.h)
from `org.kde.kworkspace` at runtime. A static import would break the menu on
the Debian 13 reference desktop, which needs `org.kde.plasma.private.sessions`.
An unavailable backend disables the corresponding actions. Both paths keep
KDE's capability checks and session handling.

Private integrations still have a specific job. Layer surface position correction
needs Qt platform geometry bookkeeping, and native popup placement needs Qt
Wayland positioner overrides. Plasma's media, audio and launcher status adapters
retain per-application matching, badges and privacy behavior. Recheck these
contracts when raising the Qt or Plasma baseline.

## Sources consulted

- [Plasma PanelView](https://github.com/KDE/plasma-workspace/blob/master/shell/panelview.cpp)
- [Plasma AutoHideScreenEdge](https://github.com/KDE/plasma-workspace/blob/master/shell/autohidescreenedge.cpp)
- [KDE screen-edge protocol](https://github.com/KDE/plasma-wayland-protocols/blob/master/src/protocols/kde-screen-edge-v1.xml)
- [KDE WaylandTasksModel](https://github.com/KDE/plasma-workspace/blob/master/libtaskmanager/waylandtasksmodel.cpp)
- [KWin layer-shell windows](https://github.com/KDE/kwin/blob/master/src/layershellv1window.cpp)

These inform the design; they do not replace desktop validation of this host.

### Edge input corridor

The pointer region also includes the gap between capsule and physical screen
edge, with a connector through outward rounded corners and an edge strip across
the full surface recall span. This lets edge-only recall produce hover entry and
subsequent exit, rearming dodge after the existing leave grace period. It allows
continuous magnification while moving along the physical edge. Interior drawing
margins remain click-through. This corridor is neither painted nor used for
window collision, and follows capsule geometry for future configurable spacing.

## Persistent settings and launcher stage

`DockSettings` owns a validated QVariantMap backed by QSettings in the application's
own INI file. Unknown keys are ignored, numeric ranges are clamped and non-finite
values fall back to defaults. Launcher URLs are structured desktop-entry URLs,
normalized/deduplicated without interpreting commands. The first save writes
the complete migrated profile. Later edits compare against the last successful
write so temporary session overrides cannot hide unsaved changes. SettingsFile
edits a private INI snapshot under the destination lock and commits it with
QSaveFile. This keeps failed writes out of the shared QSettings cache. A dock
and its collection entry are committed together. Rejected launcher changes
restore the saved order and sort binding. Demo/smoke modes use memory only.

`DockHost` owns the view, controller and screen-edge adapter as one lifecycle unit.
The first configuration request creates the engine in `src/settingswindow.cpp`
and loads `Settings.qml`. Later requests reuse that window. Smoke tests and `--settings` exercise
the engine at startup. Both shadow editors use `qml/ShadowSettings.qml` with
separate keys. Each engine has its own translation context.
LayerShellQt::Window::get
selects layer-shell for the dock only; the former process-wide Shell::useLayerShell
call is removed, leaving configuration windows on normal xdg-shell. The configuration
window can take keyboard focus while the dock cannot. Settings/menu interaction
inhibits hiding. Screen/edge changes queue reconstruction of the host, destroying
QML before the controller; this surface recreation is not used for ordinary dodge.

The live TasksModel uses the configured sort order and enables separateLaunchers
and task reordering for manual sorting. It enables launchInPlace in every mode. Pin/Unpin
calls its native requestAddLauncher/requestRemoveLauncher methods and persists the
resulting launcherList. Settings reorder that list without modifying desktop files
or launching shell commands. The controller uses a separate ungrouped collision model.

Source reference: LayerShellQt `src/interfaces/window.cpp` (including v6.3.4) for
per-window shell selection; KDE `libtaskmanager/tasksmodel.h` for launcher APIs.
These APIs are used, not copied into this repository.

### Context menu placement and reorder gestures

Context menus use both coordinates of the click on the dock. Keyboard menus
use the selected icon center. The native anchor is relative to the actual
parent popup when the applications menu is already open. Saved
launcher lists are observed directly from DockSettings; external order changes
reset the native manual sort map through SortDisabled -> SortManual. Native drag
moves keep their current manual map and sync/persist only at release.

The root DragHandler outlives moving delegates, uses the system movement threshold
and never starts applications. Dragging inhibits dodge and temporarily removes
zoom; native TasksModel enforces pinned/unpinned barriers. A task-count change ends
the current drag instead of retaining a stale row index.

### Native popup positioner follow-up

Desktop testing confirmed that explicit QML popup coordinates alone did not fix
placement on the maintainer's Qt version. Recent Qt Quick sets
`parentControlGeometry` from the Menu's parent Item, and Qt Wayland uses that
rectangle instead of the requested window coordinates. A root-parented menu is
therefore anchored at the root's bottom-left, independently of the click.

`PopupAnchor` now supplies an explicit parent-local one-pixel anchor and inward
xdg positioner gravity via Qt's `_q_waylandPopup*` compatibility properties.
It applies before the popup role is created (SurfaceCreated), updates a reused
popup before opening, and only targets Popup windows transient to the prepared
dock window. QPointers handle window destruction; other settings-window popups
are untouched. Anchors are clamped inside the host surface; KWin can slide the
menu to fit the output. This does not resize the dock or change input/collision
regions. The QML position remains a fallback for non-Wayland previews.

The adapter uses no new dependency or private header, but the property names are
an internal Qt compatibility contract and must be checked after Qt upgrades.
Sources consulted (APIs used, no source copied):
- [Qt Quick popup parent control geometry](https://github.com/qt/qtdeclarative/blob/dev/src/quicktemplates/qquickpopupwindow.cpp)
- [Qt Wayland positioner overrides](https://github.com/qt/qtbase/blob/dev/src/plugins/platforms/wayland/plugins/shellintegration/xdg-shell/qwaylandxdgshell.cpp)
- [Qt 6.8 positioner compatibility](https://github.com/qt/qtwayland/blob/6.8/src/plugins/shellintegration/xdg-shell/qwaylandxdgshell.cpp)

### Desktop identity and host portal

Qt registers `org.sarbalabs.PlasmaNextDock` with the host portal. The matching
.desktop file existed, but its `Exec=plasma-next-dock` required the portal process
PATH to contain the install directory. GLib desktop-entry loading checks the
executable and can reject the whole entry if it cannot resolve it. Installation
now generates a quoted absolute Exec path, honoring install-time --prefix and
DESTDIR without embedding the staging root. This needs no portal restart,
PATH modification or global desktop configuration change. A nonstandard prefix
outside XDG application search directories still requires normal XDG discovery.
Source: [GLib desktop app info loading](https://github.com/GNOME/glib/blob/main/gio/gdesktopappinfo.c).

## Application overflow

Task count determines the dock's occupied length. Icon size, capsule thickness
and spacing retain their configured values as more windows open. Cross-axis
fitting still protects against impossible settings on a very small output.

The layout measures blocks in model order including the current hover zoom and
insertion gap. It allocates fixed modules and separators first. Pinned and
unpinned applications share the remaining length. A block that fits receives
its natural width, leaving the balance for the other. When both overflow, each
gets half of the available space. Extended docks anchor the resulting zones at
the start, center and end. Compact docks pack them together.

Each application block has its own Flickable with a clamped offset. Keyboard
navigation reveals the selected icon in its block. During external drag and
drop the edge-scroll timer targets the overflowing block under the pointer.

Wheel input is received by unrotated root-level handlers rather than the
Flickable's content. Explicit Mouse|TouchPad acceptance also enables synthesized
system wheel events (Qt rejects them with the default Mouse-only filter).
Separate axis handlers feed one routing function; diagonal input is consumed once,
pixel deltas take precedence and the current event position updates hover mapping.
With the context menu closed, the handlers run when either application block
overflows or group cycling is enabled. The pointer selects the block to scroll.
Source reference: Qt `src/quick/handlers/qquickwheelhandler.cpp`,
`wantsPointerEvent()` device/source and orientation checks (Qt 6.8).

## Group presentation and previews

The presentation TasksModel groups application windows. A separate GroupDisabled
model supplies individual window geometry to DockController with the same activity
and desktop filters. Launcher persistence remains on the presentation model.
WindowPreviewModel exposes only the selected task's leaves via persistent indexes;
its queued, coalesced updates avoid reading the model mid-notification.

Main.qml supplies a shared TaskPreview to PlasmaCore.ToolTipArea. Explicit
Bottom/Top/Left/Right edge location chooses the inward side; the actual icon is
its visual anchor. Native Plasma handles tooltip placement and theming rather than
PopupAnchor, which remains specific to context menus. Preview visibility inhibits
dodge until the native interactive tooltip dismisses. See window-previews.md.

### Known layer-surface origin

Qt Wayland can report the screen origin for ordinary top-level windows even when
layer-shell places them elsewhere. LayerSurfacePosition publishes the host's known
edge-centered surface origin to Qt's coordinate mapping without moving/resizing
the compositor surface. Native Plasma tooltip placement then has a valid parent
origin. Keep this per-window adapter separate from PopupAnchor (xdg menus), and
never change Qt's process-wide fixed-position flag. See window-previews.md.

## Indicator composition and compositor animation

DockIndicators uses an upright resting lane, separate from the magnified icon.
Only its longitudinal extent follows the slot; its cross-axis anchor stays fixed
to the capsule. Fractional centering is preserved on rotated vertical layouts.
It never changes layout dimensions. It composes KSvg native frames/strips and group elements with
CustomIndicators. The existing macOS dot remains in its original slot geometry.
IndicatorTaskState observes model events and reads at most eight children; icon
colors share the existing lazy ImageColors loader with the glow.

IndicatorsSettings adapts the prior plasmoid's configuration page to this host's
settings map and Apply/Close transaction. No KConfig/Plasmoid dependency is added.
The configuration engine has its own KLocalizedQmlContext using plasma-next-dock.

ScreenEdge registers a KWindowEffects slide hint for its edge and preserves native
hide/recall ownership. Registration is cached and restored after surface lifecycle
changes; KWindowEffects handles effect-manager availability. There is no client
position/opacity animation, polling or global KWin configuration mutation.

## Capsule effects ownership

The standalone host owns one BackgroundEffects instance for its QQuickWindow.
DockController emits capsuleChanged only for capsule geometry/radius changes,
separately from animated icon input regions. This supplies the same effective
radius used by CapsuleBackground, its border, gloss, glow and collision path.

BackgroundEffects coalesces GUI-thread updates, caches the rasterized region, and never observes render-thread/per-frame signals. It
restores after show/exposure, native surface creation and application palette
changes, clears requests before surface destruction, and defers application until
visible/exposed. KWindowSystem independently restores remembered requests when its
Wayland effect managers return. Native compositor hiding preserves the mapped
surface and its requests; it does not require a QWindow hide event.

There is no PanelView in this process to overwrite the dock's effects. The old
plasmoid's panel mask/floating and delayed Plasma theme hooks would solve shared
panel ownership issues that do not exist here and are intentionally not imported.
See backgrounds.md for fallback, visual limits and desktop acceptance.

### Border and independent spacing refinement

User feedback removed ineffective blur saturation/contrast/brightness controls
and native contrast registration. The old INI keys are ignored. BackgroundEffects
now owns blur alone. CapsuleBackground exposes its existing border width/color;
theme color stays the default, with an explicit custom override and zero-width off.

Separate iconSpacing, horizontalPadding (long-axis ends) and verticalPadding
(short-axis thickness) replace the shared/hardcoded 10/12/10 values. AdaptiveLayout
budgets all three before zoom and output fitting. Adding tasks preserves these
distances. A small output can still limit the fit across the dock's thickness.
Short capsules use actual content plus end padding rather than a minimum 160 px.
The canvas retains magnification headroom, and input/dodge use the updated capsule.

### Configurable magnification reach and lift

blastRadius (0–8, default 2) controls the number of neighboring icon centers within
the squared falloff. The existing 2.4-icon denominator is preserved at the default
(radius + 0.4). At radius zero, only the nearest icon stays magnified
when the pointer stops. Between icon centers the dock interpolates their
two complete zoom profiles. Separators add distance between these centers
without becoming targets. Icons that exchange magnification share a frame
clock, keeping the actual slot widths in step through a reversal. Fixed-size
modules and separate extended zones bound each wave.
Near a run boundary the available neighbors share the falloff within the
configured reach. Crossing onto a fixed icon releases the wave through the
gap. The compact capsule uses the sum of the actual animated slot widths
on that frame, including during entry and exit. The animation clock publishes
the weights of all moving or magnified slots together. The row packs this
snapshot once per step. Lift at 100% zoom needs no rearrangement along the dock.

AdaptiveLayout computes a bounded sum of falloff weights for the selected radius.
The same budget caps overlapping animation tails and reserves canvas length before
hover, preventing clipping or a wide radius being flattened by the old fixed budget.
The default keeps the former two-icon-equivalent reserve.

hoverLift (0–64 logical px, default 0) adds an inward offset using the same animated
weight, independent of zoom amplitude. It works even at 100% magnification. Extra
headroom is reserved before hovering, participates in adaptive fitting, and never
changes the resting capsule or dodge region. Input lanes cover the complete lift/bounce envelope to the physical edge; preview
anchors follow the actual lifted icon. Indicators remain in their separate resting lane.

## Application status adapters

TaskStatus composes installed plasma-pa, MPRIS and SmartLauncherItem APIs without
instantiating the full taskmanager Backend. Overlay and preview controls stay
independent of geometry, collision, background effects and running indicators.
Matching refreshes follow model events rather than animation frames. See
[application-status.md](application-status.md) for lifecycle, defaults and tests.

## Presentation behavior and boundary

BehaviorSettings drafts and persists only its own keys. LiveTasks applies native
KDE grouping/sorting/filtering to the presentation model, leaving the ungrouped
collision model's scope unchanged. TaskBehavior routes click/cycle requests without
creating another backend. Output geometry is global logical geometry.

TaskRows supplies the physical order of entries and explicit separators from
the profile's module zones. It skips empty modules and collapses adjacent
separators. AdaptiveLayout checks whether neighboring zones touch before
allocating a boundary separator. Scrolling an overflowing application block
takes precedence over cycling the group under the pointer. [Task behavior](behavior.md)

## Icon bounce composition

TaskBounce produces a normalized jump/rebound offset; Main adds it to icon hover
lift along the inward cross-axis. AdaptiveLayout reserves maximum headroom before
animation. Indicators and capsule stay in their resting geometry. Task input
lanes cover the reserved bounce envelope through to the physical edge without
following the animated y coordinate. Dodge uses the resting geometry for the selected layout mode.
Native task startup/attention roles and launch requests drive animations; disabled,
dragging, hidden-policy and preview states stop them at rest. See bounce.md.

### Window-level magnification input

DockController observes the dock QQuickWindow's pointer events without consuming
them. Its target item maps window coordinates into the dock; hover is membership
in the same region used by the Wayland input mask. The band spans inter-icon gaps and uses the maximum zoom and lift while hovered, so a shrinking neighbour cannot uncover the pointer mid-crossing. Individual lanes still target clicks and drops. Main updates magnification's
logical pointer index only for changed positions or real window entry, not child
hover re-delivery during bounce. The previous root HoverHandler is removed; native
menu/tooltip/audio input routing remains intact. Target/window changes detach the
observer. New task delegates enable zoom interpolation only after initialization.

The magnification anchor retains its delegate/service identity and fractional
position, not only a numeric model row. Index changes remap it without consulting
animated geometry. A replacement delegate recovers the service anchor and snaps
its initial zoom before enabling interpolation; real pointer movement replaces the
anchor. This prevents first-window proxy transitions briefly reducing icon size.

## Installed applications and external drag

LauncherResolver is shared as an API by the settings and dock engines. Each
resolver indexes installed applications on demand and invalidates its index on
`KSycoca::databaseChanged`. Local offers recheck the canonical path against
the installed entry, including after a symlink changes. The picker and the
All Applications view share visibility and collation rules. Drop validation
also accepts installed hidden entries for running tasks. ExternalDrop owns only drag reception and a single-shot
activation timer; a separate persistent MenuTarget protects against row reuse.
Native TasksModel handles pinning and opening URLs. See external-drops.md for the
accepted URL policy, UI behavior, limitations and desktop validation checklist.

During explicit keyboard navigation the selected host temporarily requests layer-shell on-demand keyboard interactivity. Escape, activation and loss of window focus return it to no keyboard interactivity. Demo and smoke runs do not register a global shortcut.
