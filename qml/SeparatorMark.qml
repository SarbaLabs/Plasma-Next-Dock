// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "code/SeparatorGeometry.js" as Geometry

Item {
    id: mark
    required property var options
    required property real iconSize
    required property real iconSpacing
    required property real fitScale
    required property real capsuleThickness
    required property DockPalette paletteSource
    readonly property string style: options.style ?? "bar"
    readonly property int space: options.space ?? 0
    readonly property real span: Geometry.barLength(iconSize) * fitScale
    readonly property real thickness: {
        if (options.markSize > 0)
            return Math.min(options.markSize, Geometry.maximumSize(style, iconSize, space, iconSpacing)) * fitScale;
        switch (style) {
        case "dash": return Math.min(2, capsuleThickness);
        case "dot": return Math.min((space || 6) * fitScale, iconSize * fitScale * 0.2, capsuleThickness);
        case "dotted": return Math.min(3, Geometry.maximumSize(style, iconSize, space, iconSpacing)) * fitScale;
        default: return 1;
        }
    }
    readonly property color tint: paletteSource.resolve(options.colorRole ?? "automatic",
        options.color ?? "#808080", paletteSource.defaultSeparatorColor)
    visible: style !== "invisible"
    implicitWidth: style === "dash" ? Geometry.dashLength(iconSize, space) * fitScale : thickness
    implicitHeight: style === "bar" || style === "dotted" ? span : thickness

    Rectangle {
        anchors.fill: parent
        visible: mark.style !== "dotted"
        color: mark.tint
        radius: mark.style === "dot" ? width / 2 : 0
    }
    Repeater {
        model: mark.style === "dotted" ? 3 : 0
        delegate: Rectangle {
            required property int index
            objectName: "separatorDot" + index
            y: index * (mark.height - height) / 2
            width: mark.thickness
            height: width
            radius: width / 2
            color: mark.tint
        }
    }
}
