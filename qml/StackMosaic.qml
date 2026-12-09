// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: mosaic
    required property var members
    radius: width / 5
    color: Kirigami.Theme.alternateBackgroundColor
    border.color: Kirigami.Theme.disabledTextColor
    readonly property int columns: members.length > 4 ? 3 : 2
    Grid {
        anchors.centerIn: parent
        columns: mosaic.columns
        Repeater {
            model: mosaic.members.slice(0,9)
            delegate: Kirigami.Icon {
                required property string modelData
                width: mosaic.width * 0.84 / mosaic.columns
                height: width
                source: launcherResolver.describe(modelData).icon
                roundToIconSize: false
            }
        }
    }
}
