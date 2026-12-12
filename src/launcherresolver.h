// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QObject>
#include <QIcon>
#include <QUrl>
#include <QQuickWindow>
#include <QVariantList>
#include <QHash>
#include <optional>

// Installed desktop-entry identities only; never execute or import dropped files.
class LauncherResolver : public QObject
{
    Q_OBJECT
public:
    explicit LauncherResolver(QObject *parent = nullptr);
    Q_INVOKABLE QVariantList applications() const;
    Q_INVOKABLE QIcon mosaicIcon(const QStringList &members) const;
    Q_INVOKABLE QVariantMap describe(const QUrl &url) const;
    Q_INVOKABLE QString launcher(const QUrl &url) const;
    Q_INVOKABLE void dragTaskLauncher(QQuickWindow *window, const QUrl &url) const;
    Q_INVOKABLE QVariantMap classify(const QList<QUrl> &urls) const;
    Q_INVOKABLE QStringList insert(const QStringList &existing, const QStringList &added, const QString &before) const;
private:
    struct Installed {
        QHash<QString, QString> entryPaths;
        QHash<QString, QString> idsByPath;
    };
    mutable std::optional<Installed> m_installed;
};
