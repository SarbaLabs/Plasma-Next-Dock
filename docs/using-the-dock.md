# Using Plasma Next Dock

## Set up your first dock

Launch **Plasma Next Dock** from the applications menu. Right-click the capsule and choose **Configure Plasma Next Dock…**. Open **Applications and sorting → Add an application** to pick your launchers. You can also pin a running application from its context menu or drag an installed launcher onto the dock.

Choose an edge and screen in **Position and visibility**. **Always visible** reserves space for maximized windows, **Auto hide** reveals the dock at its edge, and **Dodge windows** hides the dock when a window overlaps it. Use **Apply** after changing appearance or position. Pinning an application and rearranging modules take effect immediately.

Use the dock selector and **Add dock** to create another profile. Each profile has its own launchers, filters, modules and appearance. Select **Primary screen** to follow the primary display, or select a named output to keep that dock on its assigned screen. The login setting applies to the entire collection.

## Arrange and use modules

Open **Modules** to arrange three zones: **Left / Top**, **Center** and **Right / Bottom**. Drag items within or between zones. Read the list from top to bottom to get the physical order along the dock, including in the last zone. Compact docks keep the three zones together. Extended docks place them at the two ends and in the center.

Use the effects button beside a module, or right-click its dock icon and choose **Module appearance…**. You can turn off magnification and lift together, and hide the dock indicators independently. Removable volumes keep their green (mounted) or red (unmounted) dot.

Use the visibility button to disable a module in place or enable it again. Pinned applications can move as a block and are always enabled. Use **Add separator** in any zone, drag it into position and use its delete button to remove it. A separator appears between visible modules. At a zone boundary it appears when the zones meet, including when a growing application block reaches a side module on an extended dock. When several separators meet, the first one in dock order (left to right or top to bottom) supplies the style and spacing. All keep their places and settings in the editor.

Use the gear next to a separator to choose **Bar**, **Dash**, **Dot**, **Dotted** or **Invisible**. A dash runs along the dock. Dotted draws three round dots in the same direction as the bar. The marks align with the center of the resting icons, including their offset in Free mode.

Choose a system color to follow the desktop theme, or pick a fixed color. **Thickness** controls the bar or dash and **Diameter** controls the dots. The maximum depends on the available room. The dotted style always leaves a gap between its three dots. **Separator space** independently sets the distance between neighboring blocks, even for an invisible separator. Leave it at **Default** for the usual spacing or set it to 1–256 logical pixels. Enter 0 in either size field to restore its default.

![Separator settings with Dotted style, a 6 px dot diameter, the system highlight color and 24 px of space](images/separator-settings.png)

- **Applications menu.** Browse categories and subfolders, search, or keep frequently used applications in Favorites. Drag favorites to reorder them or drag an application onto the dock to pin it.
- **Unpinned applications.** Show running applications that have no launcher on this dock. Configure sorting from the module’s context menu. Drag one of its applications into the pinned area to keep it.
- **Folders.** Add a directory from Dolphin. Drop files or folders on an existing folder shortcut to choose Move Here, Copy Here or Link Here. Hold **Shift** to move directly, **Ctrl** to copy, or **Ctrl+Shift** to link. Choose **Move Into New Folder** to name a new directory inside the target and move the dropped items there. To insert a new folder shortcut at a specific position, hold the dragged folder over the dock for two seconds, then drop it in the gap. In manual sort mode, you can reorder shortcuts on the dock. [Choose how a folder opens](#preview-a-folder).
- **Trash.** Drop external files here to move them to Trash.
- **Removable media.** USB sticks and external disks show one entry per usable volume, with its mount state. Inserted optical discs use a disc icon. On a mounted data disc, **Unmount** leaves it in the drive and **Eject** asks KDE to unmount it and open the tray. An attached ISO image also appears as a disc. **Unmount** closes its filesystem. **Eject** detaches the image from the system and leaves the ISO file on disk. A disc without a filesystem has no mount action or mount indicator. Drag a mounted volume onto Trash to unmount it. For an unmounted volume, the dock offers safe removal when the device is eligible.

## Preview a folder

Right-click a folder shortcut and choose its view, or change it in the Folders module settings. Each shortcut remembers its own choice. Click an entry in the preview to open it. The final action opens the directory in Dolphin and tells you how many more entries there are when the preview is full.

Drag a file or subfolder by its icon or name in any of the three views. Its icon or thumbnail follows the pointer. Drop it in a Dolphin folder, in an open application that accepts files, or on a dock launcher to open it with that application. The entry stays in the preview while you drag. The destination handles the drop and the preview follows any changes to the directory.

**Fan** spreads files and folders out from the shortcut. The icons and their captions tilt together, leaving the desktop visible between them. Captions follow the dock background, border, shadow and optional blur.

![A fan of four entries with Open in Dolphin at the tip](images/folder-fan.png)

**Grid** works well for pictures. The panel uses the dock appearance and grows with the number of entries, up to the space available on the screen.

![The Photo studies folder showing four landscape thumbnails and Open in Dolphin in the last grid cell](images/folder-grid.png)

**List** works well when filenames are easier to recognize than thumbnails. **Automatic** uses Fan when all entries fit in the available space and Grid otherwise.

![The Workshop folder in List view with seven named entries and Open in Dolphin below them](images/folder-list.png)

## Group pinned applications

Drag a launcher from the applications menu, running applications or the dock onto the **center** of a pinned icon. Hold for one second, then release when the mosaic appears. The same gesture adds an application to an existing stack. In manual order, aim **between** icons to open an insertion gap for a separate pin.

![A named Workbench stack with four applications and its mosaic visible on the dock](images/application-stack.png)

The mosaic shows the first four member icons. The indicator under a stack reflects the open windows of all its members, including when its first application is closed. Click the mosaic to open the grid. Edit the name at the top, drag the members to reorder them or click one to launch it. To open a document with a particular application, drag the file over the mosaic, wait for the grid to open, then drop it on the highlighted member. Hold near a scrollable edge to reach more applications.

To move a member back to the dock, drag it from the grid and release in the gap where you want it pinned. In automatic sorting modes the selected order determines its position. If removing a member leaves one application, it becomes an ordinary pin.

In manual order, drag the mosaic itself to move the whole stack. Other pins make room for it. Right-click the mosaic and choose **Ungroup applications** to put its members back at that spot in their stack order, or **Unpin stack from Dock** to remove all its shortcuts. Dragging the mosaic outside for one second also unpins the entire stack. Running applications stay open.

To pin a menu category, right-click its name in the sidebar or a subcategory in the contents and choose **Create stack on Dock**. The stack takes the category name and includes applications from its subcategories. Applications already pinned on this dock, including those in another stack, keep their places. A category with one new application creates a one-member stack. When every application is already pinned, the menu explains why there is nothing to add.

## Unpin a shortcut

Grab a pinned application or folder and drag it out of the dock. The other icons close the gap and the shortcut follows the pointer. Hold it outside for one second, then release when **Unpin** appears. Releasing earlier or returning to the dock keeps the shortcut. For a member of a stack, hold it outside both the grid and the dock.

![Firefox follows the pointer above the dock with the Unpin badge visible](images/unpin-shortcut.png)

Unpinning a folder keeps its files on disk. Removable media still use Trash for unmounting and safe removal.

## Switch windows and drop documents

Hover over a running application to see window previews. When dragging a document over a group, pause to open the previews, then hover over the window you want to bring forward. Move into that window to continue the drop. Dropping directly on the application icon opens the document with that application.

When an application block fills up, use the wheel or touchpad over that block. Pinned and unpinned applications scroll independently at the configured icon size. Other modules stay in place. During an external drag, hold the item near either end of the overflowing block to scroll it. [File and launcher drops](external-drops.md) · [Window previews](window-previews.md)

## Use the keyboard

| Action | Keys |
| --- | --- |
| Focus a dock and cycle through available docks | Meta+Alt+Space |
| Move between icons | Left / Right on a horizontal dock, Up / Down on a vertical dock |
| Jump to either end | Home / End |
| Open a launcher, activate a task, or show a group’s windows | Enter or Space |
| Open the selected icon’s context menu | Menu or Shift+F10 |
| Return from a preview or leave keyboard navigation | Escape |

The Plasma launcher shortcut (normally **Meta**) opens the dock’s Applications menu on an eligible output when the module is enabled there. A native Plasma launcher on that output takes priority. Inside the menu, use the arrows to move between the categories, application list, and session controls. Press Enter to activate the selection.

## Explore the appearance settings

Use **Appearance** to choose the background, tint, blur, border and corner radii. In **Free** mode you can set the capsule thickness independently of the icons. **Extend the Dock** stretches the background along the selected edge. **Icons and animations** controls magnification, hover lift, spacing and icon colors. Use **Indicators** to distinguish running and active windows.

On a compact dock, the capsule grows as icons magnify. It keeps a steady length
as the pointer moves between neighboring icons that magnify, then contracts when
the pointer leaves them or reaches a module with magnification switched off.

[Capsule backgrounds](backgrounds.md) · [Indicators](indicators.md) · [Task behavior](behavior.md) · [Audio and media controls](application-status.md)
