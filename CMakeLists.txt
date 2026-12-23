# SPDX-License-Identifier: GPL-2.0-or-later
cmake_minimum_required(VERSION 3.22)
project(PlasmaNextDock VERSION 1.01.12 LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
include(GNUInstallDirs)
include(CTest)
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Quick Qml WaylandClient DBus ShaderTools)
# Recent Qt releases no longer import private targets through public modules.
# Older releases provide GuiPrivate through Gui without a separate package.
if(NOT TARGET Qt6::GuiPrivate)
    find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)
endif()
find_package(KF6WindowSystem REQUIRED)
find_package(KF6GuiAddons REQUIRED)
find_package(KF6GlobalAccel REQUIRED)
find_package(KF6I18n 6.8 REQUIRED)
find_package(KF6KIO REQUIRED)
find_package(KF6Solid REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6Runner REQUIRED)
find_package(KF6IconThemes REQUIRED)
find_package(KF6Notifications REQUIRED)
find_package(PlasmaActivitiesStats REQUIRED)
find_package(Gettext REQUIRED)
ki18n_install(po)
find_package(LayerShellQt REQUIRED)
find_package(KWayland QUIET)
find_package(PlasmaWaylandProtocols REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(WaylandClient REQUIRED IMPORTED_TARGET wayland-client)
add_library(dockcore STATIC
    src/dockprofiles.cpp src/settings.cpp src/settingsfile.cpp src/launcherresolver.cpp
    src/modules/modulecatalog.cpp src/modules/modulemanager.cpp src/modules/taskrows.cpp
    src/controller.cpp src/controllerpopup.cpp src/popupanchor.cpp src/layersurfaceposition.cpp
    src/geometry.cpp src/capsulegeometry.cpp src/backgroundeffects.cpp
    src/applicationmenubackend.cpp src/menutarget.cpp src/windowpreviewmodel.cpp src/statussupport.h)
qt_add_shaders(dockcore iconcolors PREFIX "/" FILES shaders/iconcolor.frag shaders/exteriorshadow.frag)
target_include_directories(dockcore PUBLIC src)
target_link_libraries(dockcore PUBLIC Qt6::Quick Qt6::Widgets KF6::I18n KF6::I18nQml KF6::KIOFileWidgets KF6::Service KF6::Notifications Plasma::ActivitiesStats)
target_link_libraries(dockcore PRIVATE Qt6::DBus Qt6::GuiPrivate KF6::WindowSystem KF6::GuiAddons)
add_executable(plasma-next-dock
    src/main.cpp src/dockhost.cpp src/settingswindow.cpp
    src/panelreservation.cpp src/launcherrelay.cpp src/screenedge.cpp)
target_link_libraries(plasma-next-dock PRIVATE dockcore Qt6::DBus KF6::CoreAddons KF6::GlobalAccel KF6::WindowSystem Qt6::WaylandClient LayerShellQt::Interface PkgConfig::WaylandClient)
# Prefer the public screen-edge surface accessor without making a new
# development package mandatory on distributions with a split KWayland.
if(TARGET Plasma::KWaylandClient)
    target_link_libraries(plasma-next-dock PRIVATE Plasma::KWaylandClient)
    target_compile_definitions(plasma-next-dock PRIVATE PND_HAVE_KWAYLAND)
else()
    target_link_libraries(plasma-next-dock PRIVATE Qt6::GuiPrivate)
endif()
file(RELATIVE_PATH dock_autostart_entry "${CMAKE_INSTALL_FULL_BINDIR}"
    "${CMAKE_INSTALL_FULL_DATADIR}/plasma-next-dock/org.sarbalabs.PlasmaNextDock.desktop")
target_compile_definitions(plasma-next-dock PRIVATE DOCK_VERSION="${PROJECT_VERSION}" DOCK_AUTOSTART_ENTRY="${dock_autostart_entry}")
set(wayland_codegen_options)
if(Qt6_VERSION VERSION_GREATER_EQUAL 6.12)
    # Preserve the public generator API used by the adapter, explicitly (QTP0006).
    list(APPEND wayland_codegen_options PUBLIC_CODE)
endif()
qt6_generate_wayland_protocol_client_sources(plasma-next-dock ${wayland_codegen_options} FILES
    ${PLASMA_WAYLAND_PROTOCOLS_DIR}/kde-screen-edge-v1.xml)
set(DOCK_QML_FILES
    qml/Main.qml qml/LiveTasks.qml qml/DemoTasks.qml qml/MinimizeTargets.qml
    qml/ContextMenu.qml qml/TaskPreview.qml qml/WindowThumbnail.qml
    qml/ExternalDrop.qml qml/LauncherStacks.qml qml/StackPopup.qml qml/StackMosaic.qml qml/ModulePopup.qml
    qml/TaskIconArtwork.qml qml/TaskBounce.qml qml/HoverAnimation.qml
    qml/TaskStatus.qml qml/StatusOverlay.qml qml/MediaControls.qml qml/AudioService.qml
    qml/DockPalette.qml qml/CapsuleBackground.qml qml/CapsuleShadow.qml qml/CapsuleGlow.qml
    qml/DockIndicators.qml qml/CustomIndicators.qml qml/NativeTaskIndicator.qml
    qml/GroupExpanderOverlay.qml qml/IndicatorTaskState.qml qml/SeparatorMark.qml
    qml/Settings.qml qml/SettingsForm.qml qml/Measure.qml qml/ColorSetting.qml
    qml/AppearanceSettings.qml qml/IconSettings.qml qml/ShadowSettings.qml qml/IndicatorsSettings.qml qml/BehaviorSettings.qml
    qml/ApplicationsSettings.qml qml/ApplicationChooser.qml
    qml/ModulesSettings.qml qml/ModuleSettingsHost.qml qml/ModuleAppearanceSettings.qml qml/SeparatorSettings.qml
    qml/code/AdaptiveLayout.js qml/code/TaskBehavior.js qml/code/IndicatorLogic.js qml/code/SeparatorGeometry.js)
qt_add_resources(plasma-next-dock dockqml PREFIX / BASE "${CMAKE_CURRENT_SOURCE_DIR}" FILES ${DOCK_QML_FILES})
install(DIRECTORY modules/org.sarbalabs.unpinned DESTINATION ${CMAKE_INSTALL_DATADIR}/plasma-next-dock/modules)
add_subdirectory(modules/org.sarbalabs.folders)
add_subdirectory(modules/org.sarbalabs.trash)
add_subdirectory(modules/org.sarbalabs.usb)
add_subdirectory(modules/org.sarbalabs.appmenu)
qt_add_resources(plasma-next-dock relay PREFIX "/relay" BASE data FILES data/sync-launcher-relay.js)
install(DIRECTORY data/launcher-relay/ DESTINATION ${CMAKE_INSTALL_DATADIR}/plasma/plasmoids/org.sarbalabs.nextdock.launcherrelay)
qt_add_resources(plasma-next-dock appicon PREFIX "/icons" BASE data FILES data/org.sarbalabs.PlasmaNextDock.svg)
install(FILES data/org.sarbalabs.PlasmaNextDock.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(TARGETS plasma-next-dock RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
# Generate Exec at install time so --prefix overrides work too. The portal's
# PATH need not contain a user's ~/.local/bin.
configure_file(cmake/InstallDesktop.cmake.in InstallDesktop.cmake @ONLY)
install(SCRIPT "${CMAKE_CURRENT_BINARY_DIR}/InstallDesktop.cmake")
if(BUILD_TESTING)
    find_package(Qt6 REQUIRED COMPONENTS Test QuickTest)
    find_program(DOCK_KBUILDSYCOCA NAMES kbuildsycoca6 REQUIRED)
    # Exercise the modern QT_NO_PLUGIN applet packaging independently of the
    # installed Plasma version. The fixture factory aborts if instantiated.
    add_library(statusmodulefixture SHARED)
    qt_add_qml_module(statusmodulefixture
        URI plasma.applet.org.kde.plasma.taskmanager NO_PLUGIN
        RESOURCE_PREFIX /qt/qml
        OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/status-fixture/qml/plasma/applet/org/kde/plasma/taskmanager"
        SOURCES tests/statusmodulefixture.h)
    target_include_directories(statusmodulefixture PRIVATE tests)
    set_target_properties(statusmodulefixture PROPERTIES PREFIX ""
        OUTPUT_NAME "org.kde.plasma.taskmanager"
        LIBRARY_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/status-fixture/plasma/applets")
    add_executable(modulemanagertest tests/modulemanagertest.cpp)
    target_link_libraries(modulemanagertest PRIVATE dockcore Qt6::Test)
    target_compile_definitions(modulemanagertest PRIVATE FOLDERS_PACKAGE="${CMAKE_CURRENT_BINARY_DIR}/modules/org.sarbalabs.folders/package" UNPINNED_PACKAGE="${CMAKE_CURRENT_SOURCE_DIR}/modules/org.sarbalabs.unpinned" MODULE_EXAMPLE="${CMAKE_CURRENT_SOURCE_DIR}/examples/modules/org.example.counter")
    add_test(NAME dock-module-api COMMAND modulemanagertest)
    add_test(NAME dock-module-install COMMAND bash ${CMAKE_CURRENT_SOURCE_DIR}/tests/module-install.sh
        $<TARGET_FILE:plasma-next-dock> ${CMAKE_CURRENT_SOURCE_DIR}/examples/modules/org.example.counter)
    add_executable(statussupporttest tests/statussupporttest.cpp)
    target_link_libraries(statussupporttest PRIVATE dockcore Qt6::Test)
    target_compile_definitions(statussupporttest PRIVATE STATUS_FIXTURE_PATH="${CMAKE_CURRENT_BINARY_DIR}/status-fixture")
    add_dependencies(statussupporttest statusmodulefixture)
    add_test(NAME applet-status-loading COMMAND statussupporttest)
    add_executable(menulaunchprobe tests/menulaunchprobe.cpp)
    target_link_libraries(menulaunchprobe PRIVATE Qt6::Core)
    add_executable(applicationmenutest tests/applicationmenutest.cpp)
    target_link_libraries(applicationmenutest PRIVATE dockcore Qt6::Test)
    target_compile_definitions(applicationmenutest PRIVATE
        DOCK_MENU_PROBE="$<TARGET_FILE:menulaunchprobe>" DOCK_KBUILDSYCOCA="${DOCK_KBUILDSYCOCA}")
    add_dependencies(applicationmenutest menulaunchprobe)
    add_test(NAME native-application-menus COMMAND applicationmenutest)
    set_tests_properties(native-application-menus PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;LANGUAGE=en;LANG=C.UTF-8")
    add_executable(hoverqmltest tests/hoverqmltest.cpp)
    target_link_libraries(hoverqmltest PRIVATE dockcore Qt6::QuickTest Qt6::DBus KF6::Runner)
    target_compile_definitions(hoverqmltest PRIVATE APPMENU_PACKAGE="${CMAKE_CURRENT_BINARY_DIR}/modules/org.sarbalabs.appmenu/package" FOLDERS_PACKAGE="${CMAKE_CURRENT_BINARY_DIR}/modules/org.sarbalabs.folders/package" UNPINNED_SETTINGS="${CMAKE_CURRENT_SOURCE_DIR}/modules/org.sarbalabs.unpinned/Settings.qml" DOCK_TEST_LOCALE="${CMAKE_CURRENT_BINARY_DIR}/locale" DOCK_KBUILDSYCOCA="${DOCK_KBUILDSYCOCA}")
    add_dependencies(hoverqmltest pofiles foldertools menutools)
    add_dependencies(modulemanagertest foldertools)
    # Resource names determine generated paths, not only linker symbols. Never
    # reuse the application's name for another target in this build directory.
    qt_add_resources(hoverqmltest docktestqml PREFIX / BASE "${CMAKE_CURRENT_SOURCE_DIR}" FILES ${DOCK_QML_FILES})
    string(JOIN "\n" dock_resource_manifest ${DOCK_QML_FILES})
    file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/dock-resource-manifest.txt" "${dock_resource_manifest}\n")
    target_compile_definitions(hoverqmltest PRIVATE
        DOCK_RESOURCE_MANIFEST="${CMAKE_CURRENT_BINARY_DIR}/dock-resource-manifest.txt")
    add_test(NAME hover-and-render COMMAND hoverqmltest -input ${CMAKE_CURRENT_SOURCE_DIR}/tests/qml)
    # The complete QML suite can exceed the CI default on software renderers.
    set_tests_properties(hover-and-render PROPERTIES TIMEOUT 180 ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
    find_program(DOCK_DBUS_RUN_SESSION dbus-run-session REQUIRED)
    add_executable(usbmoduletest tests/usbmoduletest.cpp)
    target_link_libraries(usbmoduletest PRIVATE dockcore Qt6::DBus Qt6::Test)
    target_compile_definitions(usbmoduletest PRIVATE USB_PACKAGE="${CMAKE_CURRENT_BINARY_DIR}/modules/org.sarbalabs.usb/package")
    add_dependencies(usbmoduletest usbtools)
    add_test(NAME usb-module COMMAND ${DOCK_DBUS_RUN_SESSION} --config-file=${CMAKE_CURRENT_SOURCE_DIR}/tests/status/session.conf -- $<TARGET_FILE:usbmoduletest>)
    set_tests_properties(usb-module PROPERTIES TIMEOUT 30 ENVIRONMENT "QT_QPA_PLATFORM=offscreen;SOLID_FAKEHW=${CMAKE_CURRENT_SOURCE_DIR}/tests/usb-volumes.xml")

    add_executable(trashmoduletest tests/trashmoduletest.cpp)
    target_link_libraries(trashmoduletest PRIVATE dockcore Qt6::Test)
    target_compile_definitions(trashmoduletest PRIVATE TRASH_PACKAGE="${CMAKE_CURRENT_BINARY_DIR}/modules/org.sarbalabs.trash/package")
    add_dependencies(trashmoduletest trashtools)
    add_test(NAME trash-module COMMAND bash ${CMAKE_CURRENT_SOURCE_DIR}/tests/trash-module.sh
        ${DOCK_DBUS_RUN_SESSION} ${CMAKE_CURRENT_SOURCE_DIR}/tests/status/session.conf $<TARGET_FILE:trashmoduletest>)
    set_tests_properties(trash-module PROPERTIES TIMEOUT 45)
    add_test(NAME native-application-status COMMAND ${DOCK_DBUS_RUN_SESSION} --config-file=${CMAKE_CURRENT_SOURCE_DIR}/tests/status/session.conf -- $<TARGET_FILE:hoverqmltest> -input ${CMAKE_CURRENT_SOURCE_DIR}/tests/status)
    set_tests_properties(native-application-status PROPERTIES TIMEOUT 60 ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
    add_executable(layerpositiontest tests/layerpositiontest.cpp)
    target_link_libraries(layerpositiontest PRIVATE dockcore Qt6::Test Qt6::GuiPrivate)
    add_test(NAME layer-surface-position COMMAND layerpositiontest)
    set_tests_properties(layer-surface-position PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
    add_executable(windowpreviewtest tests/windowpreviewtest.cpp)
    target_link_libraries(windowpreviewtest PRIVATE dockcore Qt6::Test Qt6::DBus)
    add_test(NAME window-preview-model COMMAND ${DOCK_DBUS_RUN_SESSION} -- $<TARGET_FILE:windowpreviewtest>)
    set_tests_properties(window-preview-model PROPERTIES ENVIRONMENT "PND_TEST_PRIVATE_HIGHLIGHT_BUS=1")
    add_executable(settingstest tests/settingstest.cpp)
    target_link_libraries(settingstest PRIVATE dockcore Qt6::Test)
    add_test(NAME settings-persistence COMMAND settingstest)
    add_test(NAME settings-window-smoke COMMAND plasma-next-dock --demo --smoke-test --settings)
    set_tests_properties(settings-window-smoke PROPERTIES ENVIRONMENT
        "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_QUICK_CONTROLS_STYLE=org.kde.desktop")
    add_executable(backgroundeffectstest tests/backgroundeffectstest.cpp)
    target_link_libraries(backgroundeffectstest PRIVATE dockcore Qt6::Test)
    add_test(NAME background-effects COMMAND backgroundeffectstest)
    set_tests_properties(background-effects PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
    add_executable(coretest tests/coretest.cpp)
    target_link_libraries(coretest PRIVATE dockcore Qt6::Test)
    add_test(NAME geometry-and-dodge COMMAND coretest)
    set_tests_properties(geometry-and-dodge PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
    foreach(edge bottom top left right)
        add_test(NAME qml-${edge} COMMAND plasma-next-dock --demo --smoke-test --glow --edge ${edge})
        set_tests_properties(qml-${edge} PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
    endforeach()
    add_test(NAME live-model-smoke COMMAND plasma-next-dock --smoke-test)
    set_tests_properties(live-model-smoke PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
endif()
