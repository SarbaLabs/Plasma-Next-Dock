// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import "native" as Native

Item {
    id: root
    property var configuration
    property var popupHost
    signal dismiss()
    signal shapeChanged()
    readonly property var entry: popupHost?.currentEntry
    readonly property string folder: entry?.id || ""
    readonly property string preference: configuration?.folders?.find(f => f.url === folder)?.view || entry?.view || "auto"
    readonly property int edge: dockOptions.edge
    readonly property bool side: edge >= 2
    readonly property int maxW: popupHost?.contentWidthLimit || 480
    readonly property int maxH: popupHost?.contentHeightLimit || 400
    readonly property int line: Math.max(24, Math.ceil(metrics.height + 8))
    readonly property int tile: Math.max(96, Math.round(metrics.height * 7))
    readonly property int step: side ? Math.min(175, Math.max(90, maxW / 6)) : Math.max(46, metrics.height * 3)
    readonly property int fanLimit: Math.min(11, Math.max(0, Math.floor((side ? maxW : maxH) / step) - 1))
    readonly property string view: preference === "auto" ? (contents.count <= fanLimit ? "fan" : "grid") : preference
    readonly property bool shaped: view === "fan"
    readonly property int columns: Math.max(1, Math.min(6, Math.floor(maxW / tile), Math.ceil(Math.sqrt((contents.count + 1) * 1.4))))
    readonly property int capacity: view === "fan" ? fanLimit : view === "list"
        ? Math.max(0, Math.floor(Math.min(maxH, maxH * 0.82) / line) - 1)
        : Math.max(0, columns * Math.max(1, Math.min(6, Math.floor((maxH - line) / tile))) - 1)
    readonly property int shown: Math.min(capacity, contents.count)
    readonly property int remainder: contents.count - shown
    readonly property string more: remainder ? i18np("%1 more in Dolphin", "%1 more in Dolphin", remainder) : i18n("Open in Dolphin")
    readonly property int span: Math.min(maxW, Math.max(210, metrics.height * 20))
    readonly property size preferredSize: view === "list" ? Qt.size(span, line * (shown+1))
        : view === "grid" ? Qt.size(columns*tile, line + Math.ceil((shown+1)/columns)*tile)
        : side ? Qt.size(step*(shown+1), Math.min(maxH, 130)) : Qt.size(Math.min(maxW, span+70), step*(shown+1))
    readonly property real fanAnchor: side ? preferredSize.height/2 : preferredSize.width - 64
    FontMetrics { id: metrics }
    Native.FolderTools { id: tools }
    Native.FolderContents { id: contents }
    onFolderChanged: if (folder) contents.list(folder)
    function updateLimit() { contents.setLimit(capacity, view !== "list"); }
    onViewChanged: Qt.callLater(updateLimit)
    onCapacityChanged: Qt.callLater(updateLimit)
    Component.onCompleted: updateLimit()
    function inputRects(surface) {
        const result = [];
        for (let i = 0; i < tiles.count; ++i) {
            const button = tiles.itemAt(i);
            if (button) result.push(button.mapToItem(surface, Qt.rect(0,0,button.width,button.height)));
        }
        return result;
    }
    onPreferredSizeChanged: Qt.callLater(shapeChanged)
    Controls.Label {
        visible: root.view === "grid"
        width: parent.width; height: root.line
        horizontalAlignment: Text.AlignHCenter
        text: root.entry?.name || ""
        elide: Text.ElideMiddle
    }
    Repeater {
        id: tiles
        model: root.shown + 1
        delegate: Controls.ItemDelegate {
            id: button
            required property int index
            readonly property bool last: index === root.shown
            readonly property var file: contents.entries[index]
            readonly property real curve: Math.pow(index / Math.max(1,root.shown), 1.65)
            readonly property bool grid: root.view === "grid"
            readonly property bool fan: root.shaped
            readonly property string title: last ? root.more : file?.name || ""
            width: grid ? root.width / root.columns : fan ? (root.side ? root.step-4 : Math.min(root.width-52, label.implicitWidth+58)) : root.width
            height: grid ? root.tile : fan ? (root.side ? 62 : root.step-3) : root.line
            x: grid ? (index % root.columns)*width : !fan ? 0 : root.side
                ? (root.edge === 2 ? index : root.shown-index)*root.step
                : root.width-52+curve*50-width
            y: grid ? root.line + Math.floor(index/root.columns)*root.tile : !fan ? index*root.line : root.side
                ? (root.height-height)/2 + curve*24 : (root.edge === 0 ? root.shown-index : index)*root.step
            hoverEnabled: true
            Accessible.name: title
            background: Rectangle {
                radius: 5
                color: button.hovered || button.activeFocus ? Kirigami.Theme.highlightColor
                    : button.fan ? Kirigami.Theme.backgroundColor : "transparent"
                opacity: 0.94
            }
            contentItem: Item {
                Kirigami.Icon {
                    id: image
                    width: button.grid ? Math.min(82,parent.width-4) : button.fan ? Math.min(40,parent.width/2) : 16
                    height: button.grid ? Math.min(width,parent.height-label.height) : width
                    x: button.grid ? (parent.width-width)/2 : button.fan && !root.side ? parent.width-width : 0
                    y: button.grid ? 0 : (parent.height-height)/2
                    source: button.last ? "document-open-folder" : button.file?.icon || "unknown"
                }
                Controls.Label {
                    id: label
                    text: button.title
                    x: button.grid || (button.fan && !root.side) ? 0 : image.width + 5
                    width: button.grid ? parent.width : Math.max(0,parent.width-image.width-5)
                    y: button.grid ? parent.height-height : (parent.height-height)/2
                    horizontalAlignment: button.grid ? Text.AlignHCenter : Text.AlignLeft
                    elide: Text.ElideMiddle
                }
            }
            padding: grid ? 4 : 3
            onClicked: {
                if (last) tools.openInDolphin(root.folder);
                else if (file) tools.openItem(file.url);
                root.dismiss();
            }
            onXChanged: Qt.callLater(root.shapeChanged)
            onYChanged: Qt.callLater(root.shapeChanged)
            onWidthChanged: Qt.callLater(root.shapeChanged)
        }
    }
}
