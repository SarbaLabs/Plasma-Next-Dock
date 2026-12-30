# Development status and roadmap

The functional, compatibility and modular development phases are complete. Plasma Next Dock ships as source and builds against the Qt and KDE libraries on each system.

| Phase | Status | Outcome |
| --- | --- | --- |
| 1. Desktop features | Accepted | Independent docks, window previews, keyboard navigation, drag and drop, appearance and edge reservation |
| 2. Source compatibility | Validated | Shared source installer tested across distribution families, down to Plasma 6.3.6 and Qt 6.8.2 |
| 3. Code consolidation | Merged | Geometry, settings and task presentation reorganized while preserving existing profiles |
| 4. Modular v1.0 | Implemented and validated | Module API 1, per-dock module placement and five official modules |
| 5. Source distribution | Archive validated | Public repository, tested source installer, family-specific instructions and compatibility matrix |
| 6. First release | Published | [Stable tag v1.00.00 and release notes](https://github.com/SarbaLabs/Plasma-Next-Dock/releases/tag/v1.00.00) |

## Completed work

CachyOS and Debian were the first reference desktops. The maintainer also tested mixed-scale displays and hotplug on CachyOS, and verified the dock on Intel integrated graphics and Virtio on Debian. The [compatibility matrix](compatibility.md) records the distribution versions, installation methods, desktop observations and automated test coverage. The [test log](testing.md) preserves results from earlier revisions.

The modular dock supports applications menu, unpinned applications, folders, Trash and removable media modules. Each dock controls its own module placement. The native KDE launcher study is closed. The implemented Applications menu uses KDE’s application hierarchy and Plasma Search providers in a dock-owned popup. The [module guide](modules.md) describes the public contract and the [delivery record](development-history.md#modular-v10-delivery-record) preserves the original design and acceptance criteria.

The Applications menu now marks newly installed applications and their
parent categories. Offscreen coverage includes nested categories, first launch
and the three-day expiry boundary. Live desktop verification remains open.

### Source archive and public access

On 26 November 2026, CachyOS and Debian 13.7 built the same GitHub source archive for commit [`c159f86`](https://github.com/SarbaLabs/Plasma-Next-Dock/commit/c159f86589d4c230f80e93b9db76e3f955b359b5). Its SHA-256 digest matched on both machines. On each system, `./install.sh` built the extracted sources, passed all 19 CTest entries and installed the dock into a temporary prefix. The installed executable reported `plasma-next-dock 1.00.00` and rendered the demo in a Wayland session.

The repository became public on the same day. Anonymous access was verified. GitHub now requires a pull request to merge into `main`, with zero required approvals, and blocks force pushes and deletion of the branch.

## Maintenance after 1.00.00

The [post-release desktop checks](testing.md#post-release-desktop-checks) for `b249e7a` passed all 19 CTest entries on Kubuntu 26.04.1 LTS, Kubuntu 26.10, Fedora KDE 45 and openSUSE Leap 16.1. The campaign exposed a launch-bounce callback that survived removal of its task. The [task replacement tests for the fix](testing.md#bounce-during-task-replacement) passed under Wayland on Debian 13.7, both Kubuntu versions, Fedora KDE 45, openSUSE Leap 16.1 and CachyOS.

- Compact docks keep a stable capsule length while magnification passes between icons. Neighboring icons exchange space together, including across separators. The background follows the visible icon row and returns to its resting size over a module with magnification disabled. Wide hover waves update the row once per animation step. The [hover and overflow tests](testing.md#cpu-cost-of-wide-hover-waves) also check the icon widths when the zoom budget is reached.

- Each module can disable hover magnification and lift together, or hide dock indicators independently. Removable media always show mount status. These preferences are saved separately for each dock.

- Arrange modules, pinned applications and explicit separators in three ordered zones. Compact docks keep the zones together and extended docks distribute them along the edge. Separators appear between populated blocks in the same zone or across touching zones. Each separator has its own style (bar, dash, dot, three dots or invisible), system or fixed color, mark size and optional space in pixels. Visible marks follow the resting icon row in Free mode. Compact capsule length updates when icon spacing changes with separators present. Adjacent separators share a single slot using the first separator’s settings. Pinned and unpinned applications keep their configured size and scroll independently on overflow. Fixed modules, including Trash, stay in place during scrolling.

- The Removable media module handles USB disk bridges, optical discs and attached ISO images. Existing profiles retain their module placement. [Using the modules](using-the-dock.md#arrange-and-use-modules)

- Fix module context menus closing after a tooltip was shown. See the [regression checks](testing.md#module-context-menus-after-a-tooltip).

## 1.01.00 source release

The [1.01.00 release notes and source archives](https://github.com/SarbaLabs/Plasma-Next-Dock/releases/tag/v1.01.00) cover the updates listed above. Extract the archive and run `./install.sh` as your desktop user. The [compatibility matrix](compatibility.md) records the tested desktop configurations.

An AUR submission is deferred.

The [development history](development-history.md) includes the original PR notes and the [indicator parity checklist](development-history.md#final-version-parity-requirement).

## 1.01.10 source release

This release adds per-folder previews, named application stacks and drag-out unpinning. [Illustrated guide](using-the-dock.md#preview-a-folder) · [Release notes and source archives](https://github.com/SarbaLabs/Plasma-Next-Dock/releases/tag/v1.01.10)

### Drag shortcuts out of the dock

Validated on CachyOS. Dragging a pinned application or folder outside the dock
closes the gap immediately and enables unpinning after one second. This
replaces shortcut removal via Trash. Removable media retain their Trash
actions for unmount and eject.

### Folder previews

The maintainer validated the per-folder views, including the tilted Fan captions. [Folder preview checks](testing.md#folder-previews)

### Pinned application groups

Pinned launchers can share a named, scrollable grid per dock. Both incoming and pinned applications can form or join a group with a one-second center hover. A member can be dragged back between dock pins or unpinned by holding it outside both surfaces. Document drags
can target individual members. The maintainer validated the stack gestures. [Pinned application group checks](testing.md#pinned-application-groups)

## 1.01.11 source release

Folder previews support native file drags in all views. Folder shortcuts offer copy, move and link actions with KDE keyboard modifiers. Stack indicators follow the windows of every member. The update also restores startup and stack-member dragging on Qt 6.8. The maintainer confirmed multi-dock and multi-monitor operation. [Release notes and source archives](https://github.com/SarbaLabs/Plasma-Next-Dock/releases/tag/v1.01.11) · [Desktop checks](testing.md#drag-files-from-folder-previews-and-stack-activity)

## 1.01.12 application stack management

Whole stacks support manual reordering, drag-out unpinning and ungrouping in place. Menu categories can create named stacks from their unpinned applications, including nested categories. [Using application stacks](using-the-dock.md) · [Validation](testing.md#whole-stack-and-category-actions)

## Runtime and code consolidation

The dock loads its settings window on demand, reuses layout positions during
hover and limits model updates to affected tasks. The screen-edge and session
adapters prefer public KDE interfaces when available. The existing Plasma 6.3
paths remain covered. See [architecture](architecture.md#components) and
[measurements and regression checks](testing.md#runtime-and-code-consolidation).

## Maintenance checks

The [isolated installation test](testing.md#isolated-installation-and-removal)
covers the Meta relay and leaves third-party modules intact on removal.

[Profile write failures](testing.md#profile-write-failures) now leave saved
docks and native launcher order intact.

[Folder and appearance updates](testing.md#folder-and-appearance-updates)
clear stale targets, coalesce metadata scans and preview notifications, and
keep halo sources, indicator colors and large menu dimensions consistent.

[Task updates](testing.md#task-updates) follow focus changes reported by
Plasma for recent sorting. Title updates no longer trigger a full scan.
The launcher relay skips provider discovery during cleanup.
