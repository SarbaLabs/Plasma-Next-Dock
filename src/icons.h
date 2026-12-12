// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QFileInfo>
#include <QIcon>
#include <QStandardPaths>

// Desktop entries may name a themed icon or an absolute file. Resolve the
// fallback lazily so a normal drag or mosaic does not load an extra icon.
inline QIcon launcherIcon(const QString &name)
{
    const QIcon icon = QFileInfo(name).isAbsolute() ? QIcon(name) : QIcon::fromTheme(name);
    return icon.isNull() ? QIcon::fromTheme(QStringLiteral("application-x-executable")) : icon;
}

// Keep the platform-selected theme. Also support previews on platforms whose
// theme plugin only supplies the resource path (not the XDG icon directories).
inline void initializeIconPaths()
{
    auto paths = QIcon::themeSearchPaths();
    for (const auto &data : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation)) {
        const QString icons = data + QStringLiteral("/icons");
        if (!paths.contains(icons)) paths.append(icons);
    }
    QIcon::setThemeSearchPaths(paths);
    QIcon::setFallbackThemeName(QStringLiteral("breeze"));
}
