// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
Item {
    property alias tasks: tasks
    function activate(index) {} // Deliberately inert: --demo never starts applications.
    ListModel {
        id: tasks
        ListElement { dockZone: 0; dockBlock: ""; isSeparator: false; decoration: "system-file-manager"; display: "Files"; HasLauncher: false; IsLauncher: false; IsStartup: false; IsDemandingAttention: false; IsWindow: false; IsActive: false }
        ListElement { decoration: "internet-web-browser"; display: "Browser"; HasLauncher: false; IsLauncher: false; IsStartup: false; IsDemandingAttention: false; IsWindow: false; IsActive: false }
        ListElement { decoration: "utilities-terminal"; display: "Terminal"; HasLauncher: false; IsLauncher: false; IsStartup: false; IsDemandingAttention: false; IsWindow: false; IsActive: false }
        ListElement { decoration: "accessories-text-editor"; display: "Editor"; HasLauncher: false; IsLauncher: false; IsStartup: false; IsDemandingAttention: false; IsWindow: false; IsActive: false }
        ListElement { decoration: "systemsettings"; display: "Settings"; HasLauncher: false; IsLauncher: false; IsStartup: false; IsDemandingAttention: false; IsWindow: false; IsActive: false }
    }
}
