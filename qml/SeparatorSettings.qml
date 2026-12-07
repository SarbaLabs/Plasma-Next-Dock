// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

Controls.ApplicationWindow {
    id: window
    objectName: "separatorSettingsWindow"
    property var configuration: ({})
    signal edited(var options)
    title: i18n("Configure separator")
    color: palette.window
    flags: Qt.Dialog
    width: minimumWidth
    height: minimumHeight
    minimumWidth: Math.max(320, form.implicitWidth + 32)
    minimumHeight: form.implicitHeight + 32 + footer.implicitHeight

    GridLayout {
        id: form
        anchors.fill: parent
        anchors.margins: 16
        columns: 2
        Controls.Label { text: i18n("Style:"); color: window.palette.windowText }
        Controls.ComboBox {
            Layout.fillWidth: true
            objectName: "separatorStyleControl"
            readonly property var keys: ["bar", "dash", "dot", "invisible"]
            model: [i18n("Bar"), i18n("Dash"), i18n("Dot"), i18n("Invisible")]
            currentIndex: Math.max(0, keys.indexOf(window.configuration.style))
            onActivated: index => window.edited({style: keys[index]})
        }
        Controls.Label { text: i18n("Separator space (px):"); color: window.palette.windowText }
        Controls.SpinBox {
            objectName: "separatorSpaceControl"
            from: 0
            to: 256
            editable: true
            value: window.configuration.space ?? 0
            textFromValue: (value, locale) => value === 0 ? i18n("Default") : Number(value).toLocaleString(locale, "f", 0)
            valueFromText: (text, locale) => text === i18n("Default") ? 0 : Number.fromLocaleString(locale, text)
            onValueModified: window.edited({space: value})
        }
    }
    footer: Controls.DialogButtonBox {
        standardButtons: Controls.DialogButtonBox.Close
        onRejected: window.close()
    }
    Shortcut { sequence: "Escape"; onActivated: window.close() }
}
