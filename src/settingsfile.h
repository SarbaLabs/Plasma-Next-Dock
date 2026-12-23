// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QSettings>
#include <functional>

namespace SettingsFile {
QVariantMap read(const QString &file, const QString &group = {});
bool edit(const QString &file, const std::function<void(QSettings &)> &change);
}
