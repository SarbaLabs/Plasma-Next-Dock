// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsForm {
    id: shadow
    required property string prefix
    required property DockPalette paletteSource

    // Capsule and icon shadows have identical controls but independent drafts.
    // Keep the original profile keys and control names on both pages.
    function load(values) {
        tint.role = values[prefix + "Role"];
        tint.fixedColor = values[prefix + "Color"];
        strength.value = values[prefix + "Strength"];
        sizeControl.value = values[prefix + "Size"];
        offsetX.value = values[prefix + "X"];
        offsetY.value = values[prefix + "Y"];
    }
    function draft() {
        return {
            [prefix + "Role"]: tint.role,
            [prefix + "Color"]: tint.fixedColor.toString(),
            [prefix + "Strength"]: strength.value,
            [prefix + "Size"]: sizeControl.value,
            [prefix + "X"]: offsetX.value,
            [prefix + "Y"]: offsetY.value
        };
    }

    Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Drop shadow") }
    ColorSetting {
        id: tint
        objectName: shadow.prefix + "ColorControl"
        paletteSource: shadow.paletteSource
        defaultColor: shadow.paletteSource.shadowColor
        Kirigami.FormData.label: i18n("Color:")
    }
    Controls.SpinBox {
        id: strength
        objectName: shadow.prefix + "StrengthControl"
        from: 0; to: 100; editable: true
        Kirigami.FormData.label: i18n("Strength (%):")
    }
    Controls.SpinBox {
        id: sizeControl
        objectName: shadow.prefix + "SizeControl"
        from: 0; to: 32; editable: true
        Kirigami.FormData.label: i18n("Size (px):")
    }
    RowLayout {
        Kirigami.FormData.label: i18n("Offset (px):")
        Measure { id: offsetX; objectName: shadow.prefix + "XControl"; caption: "X"; from: -32; to: 32 }
        Measure { id: offsetY; objectName: shadow.prefix + "YControl"; caption: "Y"; from: -32; to: 32 }
    }
}
