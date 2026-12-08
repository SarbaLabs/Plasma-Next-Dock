// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

Loader {
    id: host
    required property var profile
    property string moduleId: ""
    onProfileChanged: active = false
    active: false

    function open(info, appearance = false) {
        const url = appearance ? Qt.resolvedUrl("ModuleAppearanceSettings.qml") : info.settingsUrl;
        if (!url) return;
        if (item && moduleId === info.id && source.toString() === url.toString()) {
            item.raise();
            item.requestActivate();
            return;
        }
        active = false;
        moduleId = info.id;
        setSource(url, appearance ? {title: i18n("Module appearance: %1", info.name),
            removableMedia: info.id === "org.sarbalabs.usb"} : info.settingsProperties ?? {});
        active = true;
    }
    onLoaded: {
        item.transientParent = null;
        item.configuration = Qt.binding(() => profile.values.moduleSettings[moduleId] || {});
        item.show();
        item.requestActivate();
    }
    Connections {
        target: host.item
        function onVisibleChanged() {
            if (host.item && !host.item.visible) host.active = false;
        }
        function onEdited(options) {
            host.profile.updateModuleSettings(host.moduleId, options);
        }
    }
}
