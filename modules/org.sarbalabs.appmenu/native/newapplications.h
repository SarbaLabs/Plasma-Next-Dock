// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <KApplicationTrader>
#include <KConfigGroup>
#include <KSharedConfig>
#include <KSycoca>
#include <kconfig_version.h>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDateTime>
#include <QSet>
#include <QTimer>
#include <QUrl>

// Shared by all menu instances. Keep listening for launches while popups are closed.
class NewApplications : public QObject
{
    Q_OBJECT
public:
    static NewApplications *instance()
    {
        static auto *tracker = new NewApplications(QCoreApplication::instance());
        return tracker;
    }

    bool contains(const QString &id) const { return m_pending.hasKey(id); }
    bool empty() const { return m_pending.keyList().isEmpty(); }

    void launched(const QString &id)
    {
        if (!contains(id)) return;
        m_pending.deleteEntry(id);
        save();
        Q_EMIT changed();
    }

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void resourceUsed(const QString &, const QString &, const QString &resource, double, uint, uint)
    {
        const QUrl url(resource);
        if (url.scheme() == QLatin1String("applications")) launched(url.path());
    }

private:
    explicit NewApplications(QObject *parent) : QObject(parent)
    {
        connect(KSycoca::self(), &KSycoca::databaseChanged, this, &NewApplications::refresh, Qt::QueuedConnection);
        QDBusConnection::sessionBus().connect(QStringLiteral("org.kde.ActivityManager"),
            QStringLiteral("/ActivityManager/Resources/Scoring"),
            QStringLiteral("org.kde.ActivityManager.ResourcesScoring"), QStringLiteral("ResourceScoreUpdated"),
            this, SLOT(resourceUsed(QString,QString,QString,double,uint,uint)));
        m_expiry.setSingleShot(true);
        connect(&m_expiry, &QTimer::timeout, this, &NewApplications::refresh);
        m_expiry.setTimerType(Qt::PreciseTimer);
        refresh();
    }

    void save()
    {
#if KCONFIG_VERSION >= QT_VERSION_CHECK(6, 33, 0)
        m_state->syncNow();
#else
        m_state->sync();
#endif
    }

    void refresh()
    {
        const auto today = QDate::currentDate();
        auto catalog = m_state->group(QStringLiteral("Catalog"));
        const auto previous = catalog.readEntry("Installed", QStringList());
        const QSet<QString> known(previous.begin(), previous.end());
        const bool initial = !catalog.hasKey("Installed");
        // Plasma may have seen the install and launch while the dock was stopped.
        // Read its state without touching its settings or resurrecting cleared badges.
        const auto plasma = KSharedConfig::openStateConfig(QStringLiteral("kickerstaterc"));
        const auto apps = plasma->group(QStringLiteral("Application"));
        const auto ids = plasma->group(QString()).readEntry("InstalledApps", QStringList());
        const QSet<QString> plasmaKnown(ids.begin(), ids.end());
        QSet<QString> installed;
        for (const auto &service : KApplicationTrader::query([](const KService::Ptr &s) {
            return s->isApplication() && !s->noDisplay() && s->showInCurrentDesktop();
        })) {
            const auto id = service->storageId();
            installed.insert(id);
            if (known.contains(id) && !contains(id)) continue;
            const QDate first = apps.group(id).readEntry("FirstSeen", QDate());
            if (plasmaKnown.contains(id) && !first.isValid()) {
                if (contains(id)) m_pending.deleteEntry(id);
            } else if (!known.contains(id) && (first.isValid() || !initial)) {
                m_pending.writeEntry(id, first.isValid() ? first : today);
            }
        }
        if (initial || installed != known) catalog.writeEntry("Installed", installed.values());
        for (const auto &id : m_pending.keyList()) {
            const auto first = m_pending.readEntry(id, QDate());
            if (!installed.contains(id) || !first.isValid() || first.daysTo(today) >= 3)
                m_pending.deleteEntry(id);
        }
        save();
        if (empty()) m_expiry.stop();
        else m_expiry.start(QDateTime::currentDateTime().msecsTo(today.addDays(1).startOfDay()) + 1000);
        Q_EMIT changed();
    }

    KSharedConfig::Ptr m_state = KSharedConfig::openStateConfig(QStringLiteral("plasma-next-dock-appmenu"));
    KConfigGroup m_pending = m_state->group(QStringLiteral("New"));
    QTimer m_expiry;
};
