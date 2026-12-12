// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include "modules/modulecatalog.h"
#include <QQmlApplicationEngine>
#include <QQuickWindow>

class DockProfiles;

// A single keyboard-capable settings window, independent of the layer surfaces.
class SettingsWindow final : public QQmlApplicationEngine
{
public:
    QQuickWindow *loadFor(DockProfiles &profiles, const ModuleCatalog &catalog);
    void updateOutputs();
    void selectProfile(DockProfiles &profiles);
    void open();
private:
    QQuickWindow *m_window = nullptr;
};
