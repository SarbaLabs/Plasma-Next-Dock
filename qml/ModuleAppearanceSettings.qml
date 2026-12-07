// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

Controls.ApplicationWindow {
    id: window
    property var configuration: ({})
    property bool removableMedia: false
    signal edited(var options)
    objectName: "moduleAppearanceWindow"
    flags: Qt.Dialog
    color: palette.window
    width: minimumWidth
    height: minimumHeight
    minimumWidth: Math.max(340, form.implicitWidth + 32)
    minimumHeight: form.implicitHeight + 32 + footer.implicitHeight

    ColumnLayout {
        id: form
        anchors.fill: parent
        anchors.margins: 16
        Controls.CheckBox {
            objectName: "moduleHoverControl"
            text: i18n("Magnify and lift icons on hover")
            checked: window.configuration.dockHoverEnabled !== false
            onClicked: window.edited({dockHoverEnabled: checked})
        }
        Controls.CheckBox {
            objectName: "moduleIndicatorControl"
            text: i18n("Show dock indicators")
            checked: window.configuration.dockIndicatorsEnabled !== false
            onClicked: window.edited({dockIndicatorsEnabled: checked})
        }
        Controls.Label {
            visible: window.removableMedia
            text: i18n("Mount status dots are always visible.")
        }
    }
    footer: Controls.DialogButtonBox {
        standardButtons: Controls.DialogButtonBox.Close
        onRejected: window.close()
    }
    Shortcut { sequence: "Escape"; onActivated: window.close() }
}
