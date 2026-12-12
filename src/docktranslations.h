// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <KLocalizedQmlContext>
#include <QQmlContext>
#include <QQmlEngine>

// Each dock, module host and settings window has a separate QML context.
// Install only translations here, never the host's privileged context objects.
inline void installDockTranslations(QQmlEngine *engine)
{
    auto *strings = new KLocalizedQmlContext(engine);
    strings->setTranslationDomain(QStringLiteral("plasma-next-dock"));
    engine->rootContext()->setContextObject(strings);
    QQmlEngine::setContextForObject(strings, engine->rootContext());
}
