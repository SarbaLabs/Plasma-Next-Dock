// SPDX-License-Identifier: GPL-2.0-or-later
#include "settingsfile.h"
#include <QDir>
#include <QLockFile>
#include <QSaveFile>
#include <QTemporaryDir>

// QSettings shares pending writes by path, even after a failed sync. Use a
// fresh path for each snapshot so rejected edits can never be retried later.
static QString snapshot(const QString &file, const QTemporaryDir &dir)
{
    if (!dir.isValid()) return {};
    const auto path = dir.filePath("profile.ini");
    const QFileInfo info(file);
    if (!info.exists() && !info.isSymLink()) return path;
    if (!info.isFile() || !QFile::copy(file, path)) return {};
    return path;
}

QVariantMap SettingsFile::read(const QString &file, const QString &group)
{
    if (!QFileInfo::exists(file)) return {};
    QTemporaryDir dir;
    const auto path = snapshot(file, dir);
    if (path.isEmpty()) return {};
    QSettings store(path, QSettings::IniFormat);
    if (!group.isEmpty()) store.beginGroup(group);
    QVariantMap values;
    for (const auto &key : store.childKeys()) values.insert(key, store.value(key));
    return values;
}

bool SettingsFile::edit(const QString &file, const std::function<void(QSettings &)> &change)
{
    if (!QDir().mkpath(QFileInfo(file).absolutePath())) return false;
    // Serialize the read/modify/replace with other INI writers. Do not wait
    // indefinitely on the GUI thread or lock the destination twice.
    QLockFile lock(file + ".lock");
    if (!lock.tryLock(100)) return false;
    QTemporaryDir dir;
    const auto path = snapshot(file, dir);
    if (path.isEmpty()) return false;
    QSettings store(path, QSettings::IniFormat);
    store.allKeys(); // Parse every section before accepting a possibly damaged file.
    if (store.status() != QSettings::NoError) return false;
    change(store);
    store.sync();
    if (store.status() != QSettings::NoError) return false;

    // Reopen by name after sync, which can itself replace the temporary INI.
    QFile staged(path);
    if (!staged.open(QIODevice::ReadOnly)) return false;
    const auto data = staged.readAll();
    if (staged.error() != QFile::NoError || data.isEmpty()) return false;
    QSaveFile target(file);
    if (!target.open(QIODevice::WriteOnly)) return false;
    if (!QFileInfo::exists(file) && !target.setPermissions(QFile::ReadOwner | QFile::WriteOwner)) return false;
    return target.write(data) == data.size() && target.commit();
}
