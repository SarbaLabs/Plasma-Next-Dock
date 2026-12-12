// SPDX-License-Identifier: GPL-2.0-or-later
#include "settingswindow.h"
#include "dockprofiles.h"
#include "docktranslations.h"
#include "launcherresolver.h"
#include <QGuiApplication>
#include <QScreen>

QQuickWindow *SettingsWindow::loadFor(DockProfiles &profiles, const ModuleCatalog &catalog)
{
    installDockTranslations(this);
    auto *context = rootContext();
    context->setContextProperty("dockProfiles", &profiles);
    context->setContextProperty("dockSettings", profiles.current());
    context->setContextProperty("launcherResolver", new LauncherResolver(this));
    QVariantMap metadata;
    for (auto it = catalog.cbegin(); it != catalog.cend(); ++it) metadata.insert(it.key(), it->metadata);
    context->setContextProperty("moduleCatalog", metadata);
    updateOutputs();
    load(QUrl(QStringLiteral("qrc:/qml/Settings.qml")));
    m_window = qobject_cast<QQuickWindow *>(rootObjects().value(0));
    return m_window;
}

void SettingsWindow::updateOutputs()
{
    // Labels may change on hotplug. The stored identity is always the connector.
    QStringList names{QString()};
    QVariantMap descriptions;
    for (const auto *screen : QGuiApplication::screens()) {
        const QString connector = screen->name();
        names << connector;
        const QString make = screen->manufacturer().simplified();
        QString model = screen->model().simplified();
        if (model.compare(connector, Qt::CaseInsensitive) == 0) model.clear();
        if (!make.isEmpty() && !model.startsWith(make, Qt::CaseInsensitive))
            model = model.isEmpty() ? make : make + " " + model;
        descriptions.insert(connector, model);
    }
    auto *primary = QGuiApplication::primaryScreen();
    rootContext()->setContextProperty("outputDescriptions", descriptions);
    rootContext()->setContextProperty("primaryOutput", primary ? primary->name() : QString());
    rootContext()->setContextProperty("outputNames", names);
}

void SettingsWindow::selectProfile(DockProfiles &profiles)
{
    rootContext()->setContextProperty("dockSettings", profiles.current());
    if (m_window->isVisible()) QMetaObject::invokeMethod(m_window, "openSettings");
}

void SettingsWindow::open()
{
    QMetaObject::invokeMethod(m_window, "openSettings");
    m_window->requestActivate();
}
