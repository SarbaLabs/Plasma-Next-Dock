// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Window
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
    readonly property real tiltLimit: 16
    // At the tip, a long caption extends past the icon along the opening axis.
    readonly property int tiltMargin: Math.ceil(Math.sin(tiltLimit * Math.PI / 180) * (side ? step : span)) + 4
    readonly property int fanLimit: Math.min(11, Math.max(0, Math.floor((side ? maxW : maxH - tiltMargin) / step) - 1))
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
        : side ? Qt.size(step*(shown+1), Math.min(maxH, 130 + 2 * tiltMargin)) : Qt.size(Math.min(maxW, span+70), step*(shown+1) + tiltMargin)
    readonly property real fanAnchor: side ? preferredSize.height/2 : preferredSize.width - 52 - Math.min(40, step-4)/2
    FontMetrics { id: metrics }
    Native.FolderTools { id: tools }
    Native.FolderContents { id: contents }
    onFolderChanged: if (folder) contents.list(folder)
    function updateLimit() { contents.setLimit(capacity, view !== "list"); }
    onViewChanged: Qt.callLater(updateLimit)
    onCapacityChanged: Qt.callLater(updateLimit)
    Component.onCompleted: updateLimit()
    function fanSurfaces() {
        const entries = [];
        for (let i = 0; i < fanTiles.count; ++i) {
            const tile = fanTiles.itemAt(i);
            if (tile) entries.push({label: tile.caption, icon: tile.iconItem});
        }
        return entries;
    }
    function openEntry(index) {
        if (index === shown) tools.openInDolphin(folder);
        else if (contents.entries[index]) tools.openItem(contents.entries[index].url);
        dismiss();
    }
    // Both the tilted fan and the rectangular views use the platform drag
    // threshold. The final Dolphin action remains an ordinary button.
    component PreviewButton: Controls.ItemDelegate {
        required property int index
        objectName: "folderPreviewEntry" + index
        readonly property var file: contents.entries[index]
        readonly property bool last: index === root.shown
        property bool consumedPress: false
        onPressed: consumedPress = false
        onClicked: if (!consumedPress) root.openEntry(index)
        DragHandler {
            target: null
            enabled: !parent.last && !!parent.file
            acceptedButtons: Qt.LeftButton
            onActiveChanged: if (active) {
                parent.consumedPress = true;
                tools.dragItem(parent.Window.window, parent.file.url, parent.file.icon);
            }
        }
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
        id: fanTiles
        model: root.shaped ? root.shown + 1 : 0
        onItemAdded: Qt.callLater(root.shapeChanged)
        onItemRemoved: Qt.callLater(root.shapeChanged)
        delegate: PreviewButton {
            id: fanButton
            readonly property real progress: index / Math.max(1, root.shown)
            readonly property real bend: Math.pow(progress, 1.65)
            readonly property alias caption: tag
            readonly property alias iconItem: icon
            readonly property int iconSize: Math.min(40, root.step - 4)
            readonly property int gap: 8
            readonly property real labelLimit: Math.max(1, (root.side ? root.step - 6 : root.width - 54) - iconSize - gap)
            width: tag.width + gap + iconSize
            height: Math.max(iconSize, tag.height)
            x: root.side ? (root.edge === 2 ? index : root.shown-index)*root.step + (root.step-width)/2
                         : root.width - 52 + bend*50 - width
            y: root.side ? (root.height-height)/2 + bend*24
                         : (root.edge === 0 ? root.shown-index : index)*root.step + (root.step-height)/2
                           + (root.edge === 0 ? root.tiltMargin : 0)
            // Rotate the entire entry around its icon, including the caption and its shadow.
            transform: Rotation {
                origin.x: icon.x + icon.width/2
                origin.y: fanButton.height/2
                angle: (root.edge === 0 || root.edge === 2 ? 1 : -1)
                       * fanButton.progress * Math.min(root.tiltLimit, 3*root.shown)
            }
            padding: 0
            background: null
            hoverEnabled: true
            Accessible.name: captionText.text
            contentItem: Item {
                Kirigami.Icon {
                    id: icon
                    x: root.side ? 0 : fanButton.width-width
                    anchors.verticalCenter: parent.verticalCenter
                    width: fanButton.iconSize; height: width
                    source: fanButton.last ? "document-open-folder" : fanButton.file?.icon || "unknown"
                }
                Item {
                    id: captionLayer
                    // Capture enough transparent space for the exterior border and shadow.
                    // Only tilted captions get a filtered, double-resolution texture.
                    readonly property int inkMargin: (root.popupHost?.host?.dockShadowPad ?? 0)
                        + (dockOptions.borderWidth ?? 1) + 2
                    x: (root.side ? icon.width + fanButton.gap : 0) - inkMargin
                    anchors.verticalCenter: parent.verticalCenter
                    width: tag.width + 2 * inkMargin
                    height: tag.height + 2 * inkMargin
                    layer.enabled: fanButton.index > 0 && GraphicsInfo.api !== GraphicsInfo.Software
                    layer.textureSize: Qt.size(Math.ceil(width * 2 * Screen.devicePixelRatio),
                                               Math.ceil(height * 2 * Screen.devicePixelRatio))
                    layer.smooth: true
                    layer.mipmap: true
                    Item {
                        id: tag
                        anchors.centerIn: parent
                        width: Math.min(fanButton.labelLimit, captionText.implicitWidth + 12)
                        height: captionText.implicitHeight + 4
                        Loader {
                            anchors.fill: parent
                            sourceComponent: root.popupHost?.fanLabelBackground ?? null
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: fanButton.hovered || fanButton.activeFocus
                            antialiasing: true
                            color: "transparent"
                            radius: 4
                            border.color: Kirigami.Theme.highlightColor
                            border.width: 1
                        }
                        Controls.Label {
                            id: captionText
                            renderType: captionLayer.layer.enabled
                                ? Text.CurveRendering : Text.NativeRendering
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            text: fanButton.last ? root.more : fanButton.file?.name || ""
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideMiddle
                        }
                        onWidthChanged: Qt.callLater(root.shapeChanged)
                        onHeightChanged: Qt.callLater(root.shapeChanged)
                    }
                }
            }
            onXChanged: Qt.callLater(root.shapeChanged)
            onYChanged: Qt.callLater(root.shapeChanged)
        }
    }
    Repeater {
        id: tiles
        model: root.shaped ? 0 : root.shown + 1
        delegate: PreviewButton {
            id: button
            readonly property bool grid: root.view === "grid"
            readonly property string title: last ? root.more : file?.name || ""
            width: grid ? root.width / root.columns : root.width
            height: grid ? root.tile : root.line
            x: grid ? (index % root.columns)*width : 0
            y: grid ? root.line + Math.floor(index/root.columns)*root.tile : index*root.line
            hoverEnabled: true
            Accessible.name: title
            background: Rectangle {
                radius: 5
                color: button.hovered || button.activeFocus ? Kirigami.Theme.highlightColor
                    : "transparent"
                opacity: 0.94
            }
            contentItem: Item {
                Kirigami.Icon {
                    id: image
                    width: button.grid ? Math.min(82,parent.width-4) : 16
                    height: button.grid ? Math.min(width,parent.height-label.height) : width
                    x: button.grid ? (parent.width-width)/2 : 0
                    y: button.grid ? 0 : (parent.height-height)/2
                    source: button.last ? "document-open-folder" : button.file?.icon || "unknown"
                }
                Controls.Label {
                    id: label
                    text: button.title
                    x: button.grid ? 0 : image.width + 5
                    width: button.grid ? parent.width : Math.max(0,parent.width-image.width-5)
                    y: button.grid ? parent.height-height : (parent.height-height)/2
                    horizontalAlignment: button.grid ? Text.AlignHCenter : Text.AlignLeft
                    elide: Text.ElideMiddle
                }
            }
            padding: grid ? 4 : 3
        }
    }
}
