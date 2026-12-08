// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "code/SeparatorGeometry.js" as Geometry

Controls.ApplicationWindow {
    id: window
    objectName: "separatorSettingsWindow"
    required property var profile
    readonly property string style: configuration.style ?? "bar"
    readonly property bool hasMark: style !== "invisible"
    property var configuration: ({})
    signal edited(var options)
    title: i18n("Configure separator")
    color: palette.window
    flags: Qt.Dialog
    width: minimumWidth
    height: minimumHeight
    minimumWidth: Math.max(320, form.implicitWidth + 32)
    minimumHeight: form.implicitHeight + 32 + footer.implicitHeight

    DockPalette { id: dockPalette }
    component DefaultSpinBox: Controls.SpinBox {
        from: 0
        editable: true
        textFromValue: (value, locale) => value === 0 ? i18n("Default") : Number(value).toLocaleString(locale, "f", 0)
        valueFromText: (text, locale) => text === i18n("Default") ? 0 : Number.fromLocaleString(locale, text)
    }
    GridLayout {
        id: form
        anchors.fill: parent
        anchors.margins: 16
        columns: 2
        Controls.Label { text: i18n("Style:"); color: window.palette.windowText }
        Controls.ComboBox {
            Layout.fillWidth: true
            objectName: "separatorStyleControl"
            readonly property var keys: ["bar", "dash", "dot", "dotted", "invisible"]
            model: [i18n("Bar"), i18n("Dash"), i18n("Dot"), i18n("Dotted"), i18n("Invisible")]
            currentIndex: Math.max(0, keys.indexOf(window.style))
            onActivated: index => window.edited({style: keys[index]})
        }
        Controls.Label {
            id: sizeLabel
            visible: window.hasMark
            text: window.style === "dot" || window.style === "dotted" ? i18n("Diameter (px):") : i18n("Thickness (px):")
            color: window.palette.windowText
        }
        DefaultSpinBox {
            objectName: "separatorSizeControl"
            Accessible.name: sizeLabel.text
            visible: window.hasMark
            to: Geometry.maximumSize(window.style, window.profile.values.iconSize ?? 40,
                window.configuration.space ?? 0, window.profile.values.iconSpacing ?? 10)
            value: Math.min(to, window.configuration.markSize ?? 0)
            onValueModified: window.edited({markSize: value})
        }
        Controls.Label { visible: window.hasMark; text: i18n("Color:"); color: window.palette.windowText }
        ColorSetting {
            visible: window.hasMark
            paletteSource: dockPalette
            defaultColor: dockPalette.defaultSeparatorColor
            role: window.configuration.colorRole ?? "automatic"
            fixedColor: window.configuration.color ?? "#808080"
            onRoleSelected: key => window.edited({colorRole: key})
            onFixedColorSelected: value => window.edited({color: value.toString()})
        }
        Controls.Label { text: i18n("Separator space (px):"); color: window.palette.windowText }
        DefaultSpinBox {
            objectName: "separatorSpaceControl"
            to: 256
            value: window.configuration.space ?? 0
            onValueModified: window.edited({space: value})
        }
    }
    footer: Controls.DialogButtonBox {
        standardButtons: Controls.DialogButtonBox.Close
        onRejected: window.close()
    }
    Shortcut { sequence: "Escape"; onActivated: window.close() }
}
