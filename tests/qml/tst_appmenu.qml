// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtTest
TestCase {
    id: testCase
    name: "ApplicationsMenu"
    when: windowShown
    width: 640
    height: 480
    visible: true
    Loader { id: loader; anchors.fill: parent; active: false; source: appMenuUrl }
    SignalSpy { id: updates; signalName: "edited" }
    function init() {
        width = 640;
        loader.active = true;
        tryCompare(loader, "status", Loader.Ready);
        updates.target = loader.item;
        updates.clear();
    }
    function cleanup() { loader.active = false; }

    Timer { id: releaseDrag; interval: 120; onTriggered: mouseRelease(testCase, width / 2, height / 2) }
    function test_dragSurvivesSourceRemoval() {
        loader.item.configuration = {favorites:["First.desktop"]};
        const view = findChild(loader.item, "menuContents");
        tryVerify(() => view.currentItem?.applicationId === "First.desktop");
        const tile = view.currentItem;
        // A pin can retire this entire popup while the platform drag still
        // owns the pointer. Let deferred deletion run before ending the drag.
        tile.consumedPressChanged.connect(() => Qt.callLater(() => {
            loader.active = false;
            releaseDrag.restart();
        }));
        mousePress(tile, 8, 12);
        mouseMove(tile, 32, 12);
        mouseMove(tile, 54, 12);
        tryCompare(loader, "active", false);
        tryCompare(releaseDrag, "running", false);
    }

    function test_favoriteOrder_data() { return [{tag:"grid", grid:true}, {tag:"list", grid:false}]; }
    function test_favoriteOrder(data) {
        const page = loader.item;
        const view = findChild(page, "menuContents");
        page.configuration = {favorites:["Second.desktop", "First.desktop"], favoritesGrid:data.grid};
        compare(view.interactive, false);
        page.moveFavorite("First.desktop", "Second.desktop");
        compare(updates.count, 1);
        compare(updates.signalArguments[0][0].favorites, ["First.desktop", "Second.desktop"]);
        page.enter({group:true, id:"@all"});
        page.moveFavorite("First.desktop", "Second.desktop");
        compare(updates.count, 1);
        compare(view.model.model.map(row => row.id).filter(id => ["First.desktop", "Second.desktop"].includes(id)),
                ["First.desktop", "Second.desktop"]);
    }

    function test_pinFromMenu() {
        const page = loader.item;
        let pinned = "";
        page.launcherActions = {
            pinned: url => pinned === url.toString(),
            togglePinned: url => { pinned = pinned === url.toString() ? "" : url.toString(); }
        };
        page.configuration = {favorites:["First.desktop"]};
        const view = findChild(page, "menuContents");
        tryVerify(() => view.currentItem?.applicationId === "First.desktop");
        const tile = view.currentItem;
        const action = findChild(page, "menuPinAction");
        tile.context();
        const firstLabel = action.text;
        action.triggered();
        compare(pinned, "applications:First.desktop");
        tile.context();
        verify(action.text !== firstLabel);
        action.triggered();
        compare(pinned, "");
        compare(updates.count, 0);
    }

    function test_arrowRoute_data() { return [{tag:"left sidebar", left:false}, {tag:"right sidebar", left:true}]; }
    function test_arrowRoute(data) {
        const page = loader.item;
        page.configuration = {contentLeft:data.left, favorites:["First.desktop", "Second.desktop"]};
        const search = findChild(page, "menuSearch");
        const sidebar = findChild(page, "menuCategories");
        const view = findChild(page, "menuContents");
        search.forceActiveFocus();
        keyClick(Qt.Key_Down);
        verify(sidebar.activeFocus);
        keyClick(Qt.Key_Down);
        compare(page.history[0].id, "@all");
        keyClick(data.left ? Qt.Key_Left : Qt.Key_Right);
        verify(view.activeFocus);
        keyClick(data.left ? Qt.Key_Right : Qt.Key_Left);
        verify(sidebar.activeFocus);
        keyClick(Qt.Key_Up);
        compare(page.history.length, 0);
        keyClick(Qt.Key_Up);
        verify(search.activeFocus);
    }

    function test_sessionContract() {
        // Check the installed backend without sending real session requests.
        const backend = findChild(loader.item, "sessionBar").backend;
        verify(!!backend);
        for (const action of ["Suspend", "Hibernate", "Reboot", "Shutdown", "Lock", "SwitchUser", "Logout"])
            compare(typeof backend["can" + action], "boolean", action);
        for (const method of ["suspend", "hibernate", "requestReboot", "requestShutdown", "lock", "switchUser", "requestLogout"])
            compare(typeof backend[method], "function", method);
    }

    function test_arrowFooter() {
        const page = loader.item;
        const view = findChild(page, "menuContents");
        const bar = findChild(page, "sessionBar");
        bar.backend = {canSuspend:true, canHibernate:true, canReboot:true, canShutdown:true,
                       canLock:true, canSwitchUser:true, canLogout:true};
        page.configuration = {favorites:["First.desktop"]};
        view.forceActiveFocus();
        keyClick(Qt.Key_Down);
        const buttons = bar.availableButtons();
        verify(buttons.length > 1);
        verify(buttons[0].activeFocus);
        keyClick(Qt.Key_Right);
        verify(buttons[1].activeFocus);
        keyClick(Qt.Key_Up);
        verify(view.activeFocus);
    }

    function test_plasmaSearch() {
        const page = loader.item;
        const field = findChild(page, "menuSearch");
        const view = findChild(page, "menuContents");
        page.configuration = {favorites:["Second.desktop"]};
        compare(view.model.model[0].id, "Second.desktop");
        testEnvironment.configureSearchFixture(true);
        field.text = "First";
        tryVerify(() => page.searching && !!view.model.model);
        tryVerify(() => {
            for (let i = 0; i < view.count; ++i) {
                if (view.itemAtIndex(i)?.applicationId === "First.desktop") return true;
            }
            return false;
        });
        field.clear();
        tryVerify(() => page.favoritesPage && view.currentItem?.applicationId === "Second.desktop");
        testEnvironment.configureSearchFixture(false);
        field.text = "First";
        tryVerify(() => !!view.model.model && !view.model.model.querying && view.count === 0);
    }

    function test_sessionBreakpoints() {
        const bar = findChild(loader.item, "sessionBar");
        const personal = findChild(bar, "sessionActions");
        const power = findChild(bar, "powerActions");
        tryVerify(() => power.directWidth > power.groupedWidth && personal.directWidth > personal.groupedWidth);
        const margin = width - bar.width;
        const wide = Math.ceil(margin + power.directWidth + personal.directWidth);
        width = wide + 2;
        tryCompare(personal, "compact", false);
        compare(power.compact, false);
        width = Math.ceil(margin + power.directWidth + personal.groupedWidth);
        tryCompare(personal, "compact", true);
        compare(power.compact, false);
        width -= 5;
        tryCompare(power, "compact", true);
        width = wide + 2;
        tryCompare(power, "compact", false);
        compare(personal.compact, false);
    }

    function test_menuWheel_data() {
        return [{tag:"default", speed:4}, {tag:"original", speed:1}, {tag:"maximum", speed:10}];
    }
    function test_menuWheel(data) {
        const page = loader.item;
        page.configuration = data.tag === "default" ? {favoritesGrid:false} : {favoritesGrid:false, wheelSpeed:data.speed};
        const view = page.currentView;
        view.model.model = Array.from({length:64}, (_, i) => ({name:"Application " + i, id:String(i)}));
        tryCompare(view, "count", 64);
        wait(30);
        const start = view.contentY;
        const distance = view.cellHeight * data.speed;
        function wheel(delta) { testEnvironment.wheel(view, Qt.point(12, 12), Qt.point(0, delta), false, false); }
        wheel(-120);
        wheel(-120);
        tryCompare(view, "contentY", start + 2 * distance);
        wheel(120);
        tryCompare(view, "contentY", start + distance);
        testEnvironment.wheel(view, Qt.point(12, 12), Qt.point(0, -8), false, true);
        tryCompare(view, "contentY", start + distance + 8 * data.speed);
    }

    function test_waylandWheelPhases() {
        const page = loader.item;
        page.configuration = {favoritesGrid:false};
        const view = page.currentView;
        view.model.model = Array.from({length:64}, (_, i) => ({name:"Application " + i, id:String(i)}));
        tryCompare(view, "count", 64);
        wait(30);
        const start = view.contentY;
        testEnvironment.waylandWheel(view, Qt.NoScrollPhase);
        compare(view.contentY, start); // The wheel animation advances on subsequent frames.
        tryCompare(view, "contentY", start + 60);
        testEnvironment.waylandWheel(view, Qt.ScrollUpdate);
        compare(view.contentY, start + 120); // Track the continuous gesture immediately.
    }

    function test_createStackFromNestedCategory() {
        const page = loader.item;
        const sidebar = findChild(page, "menuCategories");
        const internet = sidebar.model.findIndex(row => row.name === "Internet");
        let result = null;
        page.launcherActions = {
            categoryMembers: urls => result ? [] : urls,
            createCategory: (name, urls) => { result = {name, urls: urls.slice()}; }
        };
        verify(internet >= 0);
        tryVerify(() => !!sidebar.itemAtIndex(internet));
        const delegate = sidebar.itemAtIndex(internet);
        mouseClick(delegate, delegate.width / 2, delegate.height / 2, Qt.RightButton);
        const action = findChild(page, "createCategoryStack");
        tryVerify(() => action.visible && action.enabled);
        action.triggered();
        compare(result.name, "Internet");
        compare(result.urls, ["applications:First.desktop"]);
        page.showCategoryActions(sidebar.model[internet], delegate);
        verify(!action.enabled);
    }
    function test_plasmaBadgeExpiry() {
        loader.item.configuration = {favorites:["First.desktop", "Second.desktop"], favoritesGrid:false};
        const view = loader.item.currentView;
        tryVerify(() => !!view.itemAtIndex(1));
        verify(!findChild(view.itemAtIndex(0), "newApplicationBadge").visible);
        verify(findChild(view.itemAtIndex(1), "newApplicationBadge").visible);
    }

    function test_newApplicationBadges() {
        const page = loader.item;
        const sidebar = findChild(page, "menuCategories");
        const internet = () => sidebar.model.find(row => row.name === "Internet");
        const added = "AddedDuringTest.desktop";
        page.configuration = {favorites:["First.desktop", added]};
        const view = page.currentView;
        const badge = item => findChild(item, "newApplicationBadge");
        tryVerify(() => !!view.currentItem);
        verify(!badge(view.currentItem).visible);
        verify(!internet().hasNew);
        verify(testEnvironment.setExtraLauncher(true));
        try {
            tryVerify(() => internet().hasNew);
            tryVerify(() => !!view.itemAtIndex(1) && badge(view.itemAtIndex(1)).visible);
            tryVerify(() => badge(sidebar.itemAtIndex(sidebar.model.findIndex(row => row.name === "Internet")))?.visible);
            page.enter(internet());
            tryVerify(() => view.currentItem?.modelData?.name === "Browsers" && badge(view.currentItem).visible);
            page.enter(view.currentItem.modelData);
            tryVerify(() => page.currentView.model.model.some(row => row.id === added));
            page.enter({id:added}); // The isolated desktop entry runs /bin/true.
            tryVerify(() => !internet().hasNew);
            tryVerify(() => badge(page.currentView.itemAtIndex(
                page.currentView.model.model.findIndex(row => row.id === added)))?.visible === false);
        } finally {
            verify(testEnvironment.setExtraLauncher(false));
        }
    }

    function test_nestedNavigation() {
        const page = loader.item;
        const view = findChild(page, "menuContents");
        page.configuration = {favorites:["Second.desktop"], favoritesGrid:true, categoryGrid:false, format:3};
        verify(page.favoritesPage);
        compare(view.model.model[0].name, "Second");
        verify(view.grid);
        const internet = page.group("", false).find(row => row.name === "Internet");
        verify(!!internet);
        page.enter(internet);
        verify(!view.grid);
        const browsers = view.model.model.find(row => row.name === "Browsers");
        verify(!!browsers, JSON.stringify({internet:internet,rows:view.model.model}));
        page.enter(browsers);
        const nested = page.currentView;
        compare(nested.model.model[0].name, "First");
        verify(nested !== view);
        compare(page.history.length, 2);
        compare(findChild(page, "subcategoryName").text, "Browsers");
        tryCompare(nested, "x", 0);
        verify(nested.visible);
        page.back();
        compare(page.currentView.model.model[0].id, browsers.id);
        tryCompare(page.currentView, "x", 0);
        verify(!findChild(page, "subcategoryName").visible);
    }
}
