#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# KDE extraction convention; standard KDE strings use their installed catalogs.
"${XGETTEXT:-xgettext}" --package-name=plasma-next-dock --from-code=UTF-8 --language=JavaScript --keyword=i18n --keyword=i18np:1,2 \
    modules/org.sarbalabs.appmenu/{Main,Popup,Settings,SessionBar}.qml modules/org.sarbalabs.usb/Main.qml modules/org.sarbalabs.trash/Main.qml modules/org.sarbalabs.folders/{Main,Settings,Folders,Popup}.qml modules/org.sarbalabs.unpinned/Settings.qml qml/ModulesSettings.qml qml/SeparatorSettings.qml qml/ModuleSettingsHost.qml qml/ModuleAppearanceSettings.qml qml/DockPalette.qml qml/ApplicationsSettings.qml qml/ApplicationChooser.qml qml/ContextMenu.qml qml/Main.qml qml/StackPopup.qml qml/AppearanceSettings.qml qml/IconSettings.qml qml/ShadowSettings.qml qml/Settings.qml qml/BehaviorSettings.qml qml/IndicatorsSettings.qml qml/StatusOverlay.qml qml/MediaControls.qml -o "${podir:-po}/plasma-next-dock.pot"
"${XGETTEXT:-xgettext}" --join-existing --from-code=UTF-8 --language=C++ --keyword=i18n \
    src/main.cpp src/dockprofiles.cpp src/menutarget.cpp modules/org.sarbalabs.folders/native/folderdrop.cpp -o "${podir:-po}/plasma-next-dock.pot"
