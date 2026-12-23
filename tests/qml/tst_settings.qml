// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest
TestCase {
    name: "SettingsInterface"
    when: windowShown
    function test_shadowColumn_data() {
        return [
            {tag: "capsule", page: 1, fields: ["borderWidth", "dockShadowStrength", "glowRadius"]},
            {tag: "icons", page: 2, fields: ["iconSize", "iconShadowStrength", "bounceHeight"]}
        ];
    }
    function test_shadowColumn(data) {
        const component = Qt.createComponent("qrc:/qml/Settings.qml");
        const window = component.createObject(this);
        try {
            window.openSettings();
            window.width = 1060;
            findChild(window, "settingsNavigation").currentIndex = data.page;
            findChild(window, "glowControl").checked = true;
            const controls = data.fields.map(name => findChild(window, name + "Control"));
            tryVerify(() => controls.every(field => field.visible && field.width > 0));
            waitForRendering(window.contentItem);
            const positions = () => controls.map(field => field.mapToItem(window.contentItem, 0, 0).x);
            tryVerify(() => Math.max(...positions()) - Math.min(...positions()) <= 1, 1000,
                      "Column positions: " + positions().join(", "));
            window.width = 460;
            tryVerify(() => controls.every(field => {
                const x = field.mapToItem(window.contentItem, 0, 0).x;
                return x >= 0 && x + field.width <= window.width;
            }));
        } finally { window.destroy(); }
    }
    function test_folderPreviewCapacity() {
        const component = Qt.createComponent(String(foldersSettingsUrl).replace("Settings.qml","Popup.qml"));
        compare(component.status,Component.Ready,component.errorString());
        const folder = String(testEnvironment.folderPreviewFixture());
        const popup = component.createObject(this,{popupHost:{currentEntry:{id:folder},contentWidthLimit:620,contentHeightLimit:370}});
        verify(popup);
        try {
            for (const mode of ["auto","fan","grid","list"]) {
                popup.configuration = {folders:[{url:folder,view:mode}]};
                tryCompare(popup,"view",mode === "auto" ? "grid" : mode);
                tryVerify(() => popup.shown + popup.remainder === 40);
                verify(popup.remainder > 0);
                const first = findChild(popup, "folderPreviewEntry0");
                verify(first && first.file && !first.last);
                const dolphin = findChild(popup, "folderPreviewEntry" + popup.shown);
                verify(dolphin && dolphin.last);
                if (mode === "fan") {
                    verify(popup.shown <= 11);
                    popup.width = popup.preferredSize.width;
                    popup.height = popup.preferredSize.height;
                    const entries = popup.fanSurfaces();
                    compare(entries.length, popup.shown + 1);
                    const slope = item => {
                        const a = item.mapToItem(popup, 0, 0);
                        const b = item.mapToItem(popup, 10, 0);
                        return (b.y - a.y) / (b.x - a.x);
                    };
                    compare(slope(entries[0].label), 0);
                    const tip = entries[entries.length - 1];
                    verify(Math.abs(slope(tip.label)) > 0.05);
                    verify(Math.abs(slope(tip.label) - slope(tip.icon)) < 0.001);
                    verify(tip.label.height < tip.icon.height);
                }
                verify(popup.preferredSize.height <= 370);
            }
        } finally { popup.destroy(); }
    }
    function test_folderSwitchClearsOldTargets() {
        const component = Qt.createComponent(String(foldersSettingsUrl).replace("Settings.qml","Popup.qml"));
        const folder = String(testEnvironment.folderPreviewFixture());
        const host = id => ({currentEntry:{id,view:"list"},contentWidthLimit:620,contentHeightLimit:370});
        const popup = createTemporaryObject(component, this, {popupHost:host(folder)});
        tryVerify(() => popup.shown > 0);
        popup.popupHost = host("");
        compare(popup.shown + popup.remainder, 0);
        popup.popupHost = host(folder);
        popup.popupHost = host("https://example.invalid/");
        popup.configuration = {folders:[{url:popup.folder,view:"grid"}]};
        wait(100);
        compare(popup.shown + popup.remainder, 0);
        popup.popupHost = host(folder);
        tryVerify(() => popup.shown + popup.remainder === 40);
        // Unload while KIO may still be listing the new target.
        const pending = component.createObject(this, {popupHost:host(folder)});
        verify(pending);
        pending.destroy();
        wait(0);
    }
    function test_wideMenuSize() {
        const component = Qt.createComponent(String(appMenuUrl).replace("Popup.qml","Settings.qml"));
        const page = createTemporaryObject(component, this, {configuration:{width:3000}});
        compare(findChild(page,"menuWidth").value, 3000);
    }
    function test_folderEditor() {
        const host = Qt.createComponent("qrc:/qml/ModuleSettingsHost.qml");
        const loader = host.createObject(this, {profile: dockSettings});
        loader.open({id: "org.sarbalabs.folders", settingsUrl: foldersSettingsUrl});
        tryCompare(loader, "status", Loader.Ready);
        const editor = findChild(loader.item, "folderEditor");
        const sort = findChild(loader.item, "folderSortControl");
        const drop = findChild(loader.item, "folderDropArea");
        tryVerify(() => drop.width > 40 && drop.height > 40);
        const urls = ["file:///usr", "file:///tmp", "file:///usr/", "file:///etc/hosts"];
        verify(testEnvironment.externalDrag(drop, Qt.point(40, 40), urls, 0));
        verify(testEnvironment.externalDrag(drop, Qt.point(40, 40), urls, 2));
        compare(editor.rows.length, 2);
        editor.move("file:///tmp", 0);
        compare(editor.rows[0].name, "tmp");
        editor.updateShortcut("file:///usr", {view:"list"});
        editor.setIcon("file:///usr", "folder-red");
        compare(editor.rows[1].view,"list");
        compare(editor.rows[1].icon, "folder-red");
        sort.activated(1);
        verify(!editor.manual);
        editor.move("file:///usr", 0);
        sort.activated(0);
        compare(editor.rows[0].name, "tmp");
        editor.remove("file:///tmp");
        editor.remove("file:///usr");
        compare(editor.rows.length, 0);
        loader.destroy();
    }
    function test_applyAndDiscard() {
        const component = Qt.createComponent("qrc:/qml/Settings.qml");
        compare(component.status, Component.Ready, component.errorString());
        const window = component.createObject(this);
        verify(window !== null);
        window.openSettings();
        const screen = findChild(window, "screenControl");
        const edge = findChild(window, "edgeControl");
        const alignment = findChild(window, "dockAlignmentControl");
        const visibility = findChild(window, "visibilityModeControl");
        compare(visibility.count, 3);
        compare(visibility.textAt(0), i18n("Always visible"));
        compare(visibility.textAt(1), i18n("Auto hide"));
        compare(visibility.textAt(2), i18n("Dodge windows"));
        compare(alignment.currentIndex, 1);
        alignment.currentIndex = 2;
        edge.currentIndex = 2;
        compare(alignment.textAt(2), i18n("Bottom"));
        compare(alignment.currentIndex, 2);
        edge.currentIndex = 0;
        compare(alignment.textAt(2), i18n("Right"));
        visibility.currentIndex = 0;
        verify(screen.implicitWidth > 0 && edge.implicitWidth > 0);
        verify(screen.textAt(1).includes("DP-1") && screen.textAt(1).includes("AOC 2590G4"));
        verify(screen.textAt(2).startsWith("DP-2") && screen.textAt(2).endsWith("…"));
        compare(screen.textAt(3), "HDMI-1");
        screen.activated(2);
        compare(window.draftScreen, "DP-2");
        screen.activated(0);
        const preferred = screen.implicitWidth;
        window.width = 800;
        wait(0);
        compare(screen.implicitWidth, preferred);
        window.width = 460;
        wait(0);
        compare(screen.implicitWidth, preferred);
        verify(!findChild(window, "unpinnedSortControl"));
        const host = Qt.createComponent("qrc:/qml/ModuleSettingsHost.qml");
        const loader = host.createObject(this, {profile: dockSettings});
        const info = {id: "org.sarbalabs.unpinned", settingsUrl: unpinnedSettingsUrl};
        loader.open(info);
        tryCompare(loader, "status", Loader.Ready);
        verify(loader.item.visible);
        const moduleSort = findChild(loader.item, "unpinnedSortControl");
        verify(moduleSort !== null);
        compare(moduleSort.count, 4);
        const pinOrder = dockSettings.values.taskSort;
        loader.item.edited({showLabels: false});
        moduleSort.activated(2);
        compare(dockSettings.values.moduleSettings["org.sarbalabs.unpinned"].sort, "desktop");
        compare(dockSettings.values.taskSort, pinOrder);
        loader.item.close();
        tryCompare(loader, "active", false);
        loader.open(info);
        tryCompare(loader, "status", Loader.Ready);
        const reopenedSort = findChild(loader.item, "unpinnedSortControl");
        compare(reopenedSort.currentIndex, 2);
        compare(loader.item.configuration.showLabels, false);
        reopenedSort.activated(0);
        loader.item.close();
        const spacing = findChild(window, "spacingControl");
        const buttons = findChild(window, "settingsButtons");
        verify(spacing !== null && buttons !== null);
        spacing.value = 30;
        window.close();
        compare(dockSettings.values.spacing, 8); // Close does not apply draft edits.
        window.openSettings();
        compare(spacing.value, 8);
        const indicators = findChild(window, "indicatorsSettings");
        verify(indicators !== null);
        indicators.cfg_indicatorMode = 2;
        indicators.cfg_indicatorMaxSegments = 7;
        findChild(window, "backgroundTypeControl").currentIndex = 1;
        findChild(window, "glassOpacityControl").value = 27;
        findChild(window, "borderWidthControl").value = 0;
        findChild(window, "iconSpacingControl").value = 18;
        findChild(window, "horizontalPaddingControl").value = 25;
        findChild(window, "verticalPaddingControl").value = 16;
        findChild(window, "outlineColorControl").fixedColor = "#ff0000";
        findChild(window, "outlineColorControl").role = "custom";
        findChild(window, "topLeftControl").value = 0;
        findChild(window, "blastRadiusControl").value = 4;
        findChild(window, "hoverLiftControl").value = 6;
        findChild(window, "hoverSpeedControl").value = 130;
        for (const name of ["windowPreviews", "highlightPreview", "audioIndicator", "muteOnClick", "mediaControls", "badges", "progress"])
            findChild(window, name + "Control").checked = false;
        const behavior = findChild(window, "behaviorSettings");
        verify(behavior !== null);
        verify(!findChild(window, "layoutDirectionControl"));
        verify(!findChild(window, "showSeparatorControl"));
        behavior.change("minimizeActive", true);
        behavior.change("bounceHeight", 22);
        behavior.change("bounceOnLaunch", false);
        // Applying a stale settings draft must not overwrite newly pinned apps.
        dockSettings.saveLaunchers([testLauncherUrls[0]]);
        findChild(window, "glowControl").checked = true;
        findChild(window, "glowRadiusControl").value = 116;
        findChild(window, "glowIntensityControl").value = 150;
        findChild(window, "glowOpacityControl").value = 65;
        findChild(window, "iconColorsControl").currentIndex = 1;
        findChild(window, "tintIconsControl").checked = true;
        findChild(window, "iconTintControl").role = "custom";
        findChild(window, "iconTintControl").fixedColor = "#e83a65";
        findChild(window, "iconTintSaturationControl").value = 72;
        findChild(window, "dockShadowColorControl").role = "highlight";
        findChild(window, "iconShadowColorControl").role = "custom";
        findChild(window, "iconShadowColorControl").fixedColor = "#e83257";
        findChild(window, "dockShadowStrengthControl").value = 72;
        findChild(window, "iconShadowSizeControl").value = 21;
        findChild(window, "dockShadowXControl").value = -15;
        findChild(window, "iconShadowYControl").value = 19;
        spacing.value = 40;
        buttons.applied();
        compare(dockSettings.values.spacing, 40);
        compare(dockSettings.values.minimizeActive, true);
        compare(dockSettings.values.bounceHeight, 22);
        compare(dockSettings.values.bounceOnLaunch, false);
        compare(dockSettings.values.launchers, [testLauncherUrls[0]]);
        compare(dockSettings.values.indicatorMode, 2);
        compare(dockSettings.values.indicatorMaxSegments, 7);
        window.close();
        window.openSettings();
        compare(findChild(window, "iconColorsControl").currentIndex, 1);
        compare(findChild(window, "tintIconsControl").checked, true);
        compare(findChild(window, "iconTintControl").role, "custom");
        compare(findChild(window, "iconTintControl").fixedColor, "#e83a65");
        compare(findChild(window, "iconTintSaturationControl").value, 72);
        compare(spacing.value, 40);
        compare(findChild(window, "dockShadowColorControl").role, "highlight");
        compare(findChild(window, "iconShadowColorControl").fixedColor, "#e83257");
        compare(findChild(window, "dockShadowStrengthControl").value, 72);
        compare(findChild(window, "iconShadowSizeControl").value, 21);
        compare(findChild(window, "dockShadowXControl").value, -15);
        compare(findChild(window, "iconShadowYControl").value, 19);
        compare(findChild(window, "glowRadiusControl").value, 116);
        compare(findChild(window, "glowIntensityControl").value, 150);
        compare(findChild(window, "glowOpacityControl").value, 65);
        for (const name of ["windowPreviews", "highlightPreview", "audioIndicator", "muteOnClick", "mediaControls", "badges", "progress"])
            compare(findChild(window, name + "Control").checked, false);
        compare(findChild(window, "blastRadiusControl").value, 4);
        compare(findChild(window, "hoverLiftControl").value, 6);
        compare(dockSettings.values.hoverDuration, 10);
        compare(findChild(window, "hoverSpeedControl").value, 130);
        compare(findChild(window, "backgroundTypeControl").currentIndex, 1);
        compare(findChild(window, "glassOpacityControl").value, 27);
        compare(findChild(window, "borderWidthControl").value, 0);
        compare(findChild(window, "iconSpacingControl").value, 18);
        compare(findChild(window, "horizontalPaddingControl").value, 25);
        compare(findChild(window, "verticalPaddingControl").value, 16);
        compare(findChild(window, "outlineColorControl").fixedColor, "#ff0000");
        compare(findChild(window, "outlineColorControl").enabled, false);
        compare(findChild(window, "blurSaturationControl"), null);
        compare(findChild(window, "topLeftControl").value, 0);
        const navigation = findChild(window, "settingsNavigation");
        compare(navigation.count, 7);
        navigation.currentIndex = 1;
        tryCompare(findChild(window, "backgroundTypeControl"), "visible", true);
        const mode = findChild(window, "layoutModeControl");
        const thickness = findChild(window, "capsuleThicknessControl");
        const offset = findChild(window, "iconOffsetControl");
        compare(mode.currentIndex, 0);
        verify(!thickness.visible && !offset.visible);
        mode.currentIndex = 1;
        verify(thickness.visible && offset.visible);
        verify(!findChild(window, "verticalPaddingControl").visible);
        verify(findChild(window, "horizontalPaddingControl").visible);
        thickness.value = 7;
        offset.value = -12;
        buttons.applied();
        compare(dockSettings.values.capsuleThickness, 7);
        compare(dockSettings.values.iconOffset, -12);
        verify(dockSettings.values.freeLayout);
        mode.currentIndex = 0;
        verify(findChild(window, "verticalPaddingControl").visible);
        verify(!thickness.visible && !offset.visible);
        findChild(window, "backgroundTypeControl").currentIndex = 2;
        verify(!findChild(window, "backgroundOpacityControl").visible);
        verify(findChild(window, "upperColorControl").visible);
        findChild(window, "upperColorControl").role = "highlight";
        findChild(window, "lowerColorControl").role = "custom";
        findChild(window, "lowerColorControl").fixedColor = "#123456";
        findChild(window, "bottomLeftControl").value = -22;
        findChild(window, "topOpacityControl").value = 0;
        findChild(window, "bottomOpacityControl").value = 75;
        findChild(window, "gradientMidpointControl").value = 72;
        findChild(window, "systemBlurControl").checked = true;
        const extendDock = findChild(window, "extendDockControl");
        verify(!extendDock.checked);
        extendDock.checked = true;
        verify(!findChild(window, "dockAlignmentControl").enabled);
        buttons.applied();
        compare(dockSettings.values.gradientMidpoint, 72);
        compare(dockSettings.values.systemBlur, true);
        compare(dockSettings.values.extendDock, true);
        extendDock.checked = false;
        window.openSettings();
        verify(extendDock.checked);
        compare(dockSettings.values.gradientTopRole, "highlight");
        compare(dockSettings.values.gradientBottomColor, "#123456");
        compare(dockSettings.values.gradientTopOpacity, 0);
        compare(dockSettings.values.gradientBottomOpacity, 0.75);
        compare(dockSettings.values.bottomLeftRadius, -22);
        const link = findChild(window, "linkCornersControl");
        const corners = ["topLeft", "topRight", "bottomLeft", "bottomRight"].map(
            name => findChild(window, name + "Control"));
        verify(!link.checked);
        link.click();
        for (const corner of corners) compare(corner.value, 0);
        for (let i = 0; i < corners.length; ++i) {
            corners[i].edited(-12 - i);
            for (const corner of corners) compare(corner.value, -12 - i);
        }
        buttons.applied();
        window.openSettings();
        verify(link.checked);
        compare(dockSettings.values.topRightRadius, -15);
        link.click();
        corners[1].value = 8;
        corners[1].edited(8);
        compare(corners[0].value, -15);
        buttons.applied();
        window.close();
        dockSettings.apply({grayscaleIcons: false, tintIcons: false, iconTintRole: "highlight", iconTintColor: "#3daee9", iconTintSaturation: 100, glow: false, glowRadius: 0, glowIntensity: 100, glowOpacity: 30, bounceHeight: 0, bounceOnLaunch: true, launchers: [], layoutDirection: 0, minimizeActive: false, showWindowPreviews: true, highlightPreviewWindow: true, showAudioIndicator: true, muteOnClick: true, showMediaControls: true, showBadges: true, showProgress: true, blastRadius: 2, hoverLift: 0, backgroundType: 0, backgroundOpacity: 0.35, borderWidth: 1, borderUseTheme: true, borderColor: "#808080", iconSpacing: 10, horizontalPadding: 12, verticalPadding: 10, radius: 10, spacing: 8, indicatorMode: 0, indicatorMaxSegments: 4});
        window.destroy();
    }
}
