// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: page
    required property var profile
    required property var catalog
    property string draggedId: ""
    property int targetColumn: -1
    property int insertion: -1
    readonly property var keys: ["left", "center", "right"]
    readonly property var columns: {
        const zones = profile.values.moduleZones;
        const lists = keys.map(key => Array.from(zones[key] || []));
        const known = [].concat(...lists);
        lists[2].push(...Object.keys(catalog).filter(id => !known.includes(id)));
        return lists;
    }
    readonly property var disabledIds: {
        const zones = profile.values.moduleZones;
        const placed = [].concat(...keys.map(key => Array.from(zones[key] || [])));
        return Array.from(zones.disabled || []).concat(Object.keys(catalog).filter(id => !placed.includes(id)));
    }
    function labelFor(id) {
        if (id === "#pinned") return i18n("Pinned applications");
        if (id.startsWith("#separator-")) return i18n("Separator");
        return catalog[id]?.name || id;
    }
    function save(lists, disabled) {
        profile.apply({moduleZones: {left: lists[0], center: lists[1], right: lists[2], disabled: disabled}});
    }
    function toggle(id) {
        save(columns, disabledIds.includes(id) ? disabledIds.filter(value => value !== id) : disabledIds.concat(id));
    }
    function addSeparator(zone) {
        let n = 1;
        const used = [].concat(...columns);
        while (used.includes("#separator-" + n)) ++n;
        const lists = columns.map(list => list.slice());
        lists[zone].push("#separator-" + n);
        save(lists, disabledIds);
    }
    function removeSeparator(id) {
        if (settingsWindow.moduleId === id) settingsWindow.active = false;
        save(columns.map(list => list.filter(value => value !== id)), disabledIds);
    }
    ModuleSettingsHost { id: settingsWindow; profile: page.profile }
    onProfileChanged: cancelDrag()
    function cancelDrag() { draggedId = ""; targetColumn = -1; insertion = -1; }
    function locate(point) {
        targetColumn = -1;
        for (let i = 0; i < panels.count; ++i) {
            const view = panels.itemAt(i).list;
            const local = view.mapFromItem(page, point.x, point.y);
            if (!view.contains(local)) continue;
            targetColumn = i;
            const y = local.y + view.contentY;
            const row = view.indexAt(1, y);
            const delegate = view.itemAtIndex(row);
            insertion = delegate ? row + Number(y >= delegate.y + delegate.height / 2) : view.count;
            return;
        }
    }
    function moveBlock(id, column, position) {
        const zones = {disabled: disabledIds};
        for (let i = 0; i < keys.length; ++i) {
            const ids = columns[i].slice();
            const previous = ids.indexOf(id);
            if (previous >= 0) ids.splice(previous, 1);
            if (i === column) ids.splice(previous >= 0 && previous < position ? position - 1 : position, 0, id);
            zones[keys[i]] = ids;
        }
        profile.apply({moduleZones: zones});
    }
    Controls.ScrollView {
        id: scroll
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        ColumnLayout {
            width: scroll.availableWidth
            Repeater {
                id: panels
                model: [i18n("Left / Top"), i18n("Center"), i18n("Right / Bottom")]
                delegate: Controls.Frame {
                    id: panel
                    required property int index
                    required property string modelData
                    property alias list: list
                    Layout.fillWidth: true
                    Layout.preferredHeight: contents.implicitHeight + 2 * padding
                    padding: 4
                    background: Rectangle {
                        color: Kirigami.Theme.backgroundColor
                        border.color: Kirigami.Theme.disabledTextColor
                        radius: 4
                    }
                    ColumnLayout {
                        id: contents
                        anchors.fill: parent
                        RowLayout {
                            Layout.fillWidth: true
                            Controls.Label { Layout.fillWidth: true; text: panel.modelData; font.bold: true }
                            Controls.ToolButton {
                                text: i18n("Add separator")
                                icon.name: "list-add"
                                onClicked: page.addSeparator(panel.index)
                            }
                        }
                        Kirigami.Separator { Layout.fillWidth: true }
                        ListView {
                            id: list
                            objectName: "moduleColumn" + panel.index
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(32, contentHeight)
                            interactive: false
                            clip: true
                            model: page.columns[panel.index]
                            delegate: Item {
                                id: card
                                required property int index
                                required property string modelData
                                width: list.width
                                height: Math.max(40, label.implicitHeight + 10)
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 2
                                    Kirigami.Icon {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        source: "drag-handle-symbolic"
                                    }
                                    Controls.Label {
                                        id: label
                                        Layout.fillWidth: true
                                        text: page.labelFor(card.modelData)
                                        opacity: page.disabledIds.includes(card.modelData) ? 0.6 : 1
                                        wrapMode: Text.Wrap
                                    }
                                    Controls.ToolButton {
                                        id: stateButton
                                        visible: card.modelData !== "#pinned"
                                        readonly property bool separator: card.modelData.startsWith("#separator-")
                                        readonly property bool off: page.disabledIds.includes(card.modelData)
                                        icon.name: separator ? "edit-delete" : off ? "object-hidden" : "object-visible"
                                        display: Controls.AbstractButton.IconOnly
                                        text: separator ? i18n("Remove separator") : off ? i18n("Enable module") : i18n("Disable module")
                                        Controls.ToolTip.text: text
                                        Controls.ToolTip.visible: hovered
                                        onClicked: separator ? page.removeSeparator(card.modelData) : page.toggle(card.modelData)
                                    }
                                    Controls.ToolButton {
                                        id: appearanceButton
                                        objectName: "appearance-" + card.modelData
                                        visible: !!page.catalog[card.modelData]
                                        icon.name: "preferences-desktop-effects"
                                        display: Controls.AbstractButton.IconOnly
                                        text: i18n("Module appearance: %1", label.text)
                                        Controls.ToolTip.text: text
                                        Controls.ToolTip.visible: hovered
                                        onClicked: settingsWindow.open(page.catalog[card.modelData], true)
                                    }
                                    Controls.ToolButton {
                                        id: configureButton
                                        objectName: "configure-" + card.modelData
                                        visible: stateButton.separator || !!page.catalog[card.modelData]?.settingsUrl
                                        icon.name: "configure"
                                        display: Controls.AbstractButton.IconOnly
                                        text: stateButton.separator ? i18n("Configure separator…") : i18n("Configure module: %1…", label.text)
                                        Controls.ToolTip.text: text
                                        Controls.ToolTip.visible: hovered
                                        onClicked: settingsWindow.open(stateButton.separator
                                            ? {id: card.modelData, settingsUrl: Qt.resolvedUrl("SeparatorSettings.qml"),
                                                settingsProperties: {profile: page.profile}}
                                            : page.catalog[card.modelData])
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.rightMargin: (stateButton.visible ? stateButton.width + 4 : 0)
                                        + (appearanceButton.visible ? appearanceButton.width + 4 : 0) + (configureButton.visible ? configureButton.width + 4 : 0)
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    preventStealing: true
                                    property point start
                                    onPressed: mouse => { start = mapToItem(page, mouse.x, mouse.y); }
                                    onPositionChanged: mouse => {
                                        if (!pressed) return;
                                        const p = mapToItem(page, mouse.x, mouse.y);
                                        if (!page.draggedId && Math.hypot(p.x-start.x, p.y-start.y) < Qt.styleHints.startDragDistance) return;
                                        page.draggedId = card.modelData;
                                        page.dragPoint = p;
                                        page.locate(p);
                                    }
                                    onReleased: mouse => {
                                        if (!page.draggedId) return;
                                        page.locate(mapToItem(page, mouse.x, mouse.y));
                                        const id = page.draggedId, column = page.targetColumn, at = page.insertion;
                                        page.cancelDrag();
                                        if (column >= 0) page.moveBlock(id, column, at);
                                    }
                                    onCanceled: page.cancelDrag()
                                }
                                opacity: page.draggedId === modelData ? 0.5 : 1
                            }
                            Rectangle {
                                visible: page.targetColumn === panel.index
                                width: parent.width; height: 2
                                y: (list.itemAtIndex(page.insertion)?.y ?? list.contentHeight) - list.contentY
                                color: Kirigami.Theme.highlightColor
                            }
                        }
                    }
                }
            }
        }
    }
    property point dragPoint
    Timer {
        interval: 30
        repeat: true
        running: !!page.draggedId
        onTriggered: {
            const view = scroll.contentItem;
            const direction = page.dragPoint.y < 32 ? -1 : page.dragPoint.y > page.height - 32 ? 1 : 0;
            if (direction) {
                view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + direction * 12));
                page.locate(page.dragPoint);
            }
        }
    }
    Controls.Label {
        id: ghost
        x: page.dragPoint.x + 8
        y: page.dragPoint.y + 8
        visible: page.draggedId.length > 0
        text: page.labelFor(page.draggedId)
        padding: 5
        background: Rectangle { color: Kirigami.Theme.backgroundColor; border.color: Kirigami.Theme.highlightColor }
    }
}
