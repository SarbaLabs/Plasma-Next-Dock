// SPDX-License-Identifier: GPL-2.0-or-later
#include "launcherresolver.h"
#include "urldrag.h"
#include "visibleapplications.h"
#include <KSycoca>
#include <KService>
#include <QFileInfo>
#include <QSet>
#include <QPainter>
#include <algorithm>

LauncherResolver::LauncherResolver(QObject *parent) : QObject(parent)
{
    connect(KSycoca::self(), &KSycoca::databaseChanged, this, [this] { m_installed.reset(); });
}

QVariantList LauncherResolver::applications() const
{
    QVariantList result;
    for (const auto &s : visibleApplications())
        result << QVariantMap{{"name", s->name()}, {"description", s->genericName()}, {"icon", s->icon()},
                              {"url", "applications:" + s->storageId()}};
    return result;
}
QVariantMap LauncherResolver::describe(const QUrl &url) const
{
    const auto service = url.isLocalFile() ? KService::serviceByDesktopPath(url.toLocalFile())
                                           : KService::serviceByStorageId(url.path());
    return {{"url", url.toString(QUrl::FullyEncoded)},
            {"name", service ? service->name() : QFileInfo(url.path()).completeBaseName()},
            {"icon", service ? service->icon() : QStringLiteral("application-x-executable")}};
}
QIcon LauncherResolver::mosaicIcon(const QStringList &members) const
{
    QPixmap image(64, 64);
    image.fill(Qt::transparent);
    QPainter painter(&image);
    for (int i = 0; i < qMin<qsizetype>(4, members.size()); ++i) {
        const QString name = describe(QUrl(members[i])).value("icon").toString();
        const auto icon = QFileInfo(name).isAbsolute() ? QIcon(name) : QIcon::fromTheme(name, QIcon::fromTheme("application-x-executable"));
        icon.paint(&painter, QRect(i % 2 * 32, i / 2 * 32, 32, 32));
    }
    painter.end();
    return QIcon(image);
}

QString LauncherResolver::launcher(const QUrl &url) const
{
    if (!url.isValid() || url.hasQuery() || url.hasFragment()) return {};
    const bool byId = url.scheme() == "applications" && url.authority().isEmpty();
    if (!byId && !url.isLocalFile()) return {};

    // Build an allowlist from KService, never from the dropped file. Include
    // installed NoDisplay entries, which are legitimate running tasks.
    if (!m_installed) {
        Installed index;
        const auto services = KApplicationTrader::query([](const KService::Ptr &s) { return s->isApplication(); });
        for (const auto &service : services) {
            const auto id = service->storageId();
            const auto entry = service->entryPath();
            index.entryPaths.insert(id, entry);
            const auto path = QFileInfo(entry).canonicalFilePath();
            if (!path.isEmpty() && !index.idsByPath.contains(path)) index.idsByPath.insert(path, id);
        }
        m_installed = std::move(index);
    }
    if (byId) {
        const auto id = url.path();
        return m_installed->entryPaths.contains(id) ? "applications:" + id : QString();
    }

    // A symlink can change between drag enter and drop, before KSycoca signals.
    const auto path = QFileInfo(url.toLocalFile()).canonicalFilePath();
    const auto id = m_installed->idsByPath.value(path);
    if (id.isEmpty() || QFileInfo(m_installed->entryPaths.value(id)).canonicalFilePath() != path) return {};
    return "applications:" + id;
}

void LauncherResolver::dragTaskLauncher(QQuickWindow *window, const QUrl &url) const
{
    const QUrl installed(launcher(url));
    if (!window || installed.isEmpty()) return;
    const auto service = KService::serviceByStorageId(installed.path());
    if (service) startLauncherDrag(window, installed, service->icon(), QStringLiteral("application/x-pnd-running-task"));
}

QVariantMap LauncherResolver::classify(const QList<QUrl> &urls) const
{
    if (urls.isEmpty() || urls.size() > 128) return {};
    // A module can receive a local file as data even when it is not an
    // installed launcher. Keep the ordinary task/pinning classification separate.
    QVariantMap plan{{"localFiles", std::all_of(urls.cbegin(), urls.cend(), [](const QUrl &url) {
        return url.isValid() && url.isLocalFile() && url.host().isEmpty() && url.path().startsWith('/');
    })}};
    QStringList applications;
    bool documents = false;
    bool directoriesOnly = true;
    for (const auto &url : urls) {
        if (url.isLocalFile() && QFileInfo(url.toLocalFile()).isDir()) {
            documents = true;
            continue;
        }
        directoriesOnly = false;
        const auto id = launcher(url);
        if (!id.isEmpty()) {
            if (!applications.contains(id)) applications << id;
        } else {
            if (!url.isValid() || url.isRelative() || url.scheme() == "applications"
                || url.path().endsWith(".desktop", Qt::CaseInsensitive)
                || !(url.isLocalFile() || url.scheme() == "https" || url.scheme() == "http" || url.scheme() == "smb" || url.scheme() == "sftp")) return plan;
            documents = true;
        }
    }
    // Mixed documents/launchers have no unambiguous action.
    if (documents && !applications.isEmpty()) return plan;
    plan.insert("kind", documents ? "documents" : "applications");
    plan.insert("launchers", applications);
    plan.insert("directoriesOnly", directoriesOnly);
    return plan;
}
QStringList LauncherResolver::insert(const QStringList &existing, const QStringList &added, const QString &before) const
{
    if (added.isEmpty()) return existing;
    // Keep the original spelling and order of existing pins. Resolve each
    // alias once even when a whole menu category is added at once.
    const auto anchor = launcher(QUrl(before));
    QSet<QString> known;
    qsizetype position = existing.size();
    for (qsizetype i = 0; i < existing.size(); ++i) {
        const auto id = launcher(QUrl(existing.at(i)));
        if (id.isEmpty()) continue;
        if (id == anchor && position == existing.size()) position = i;
        known.insert(id);
    }
    QStringList result;
    result.reserve(existing.size() + added.size());
    for (qsizetype i = 0; i < position; ++i) result << existing.at(i);
    for (const auto &url : added) {
        const auto id = launcher(QUrl(url));
        if (id.isEmpty() || known.contains(id)) continue;
        known.insert(id);
        result << id;
    }
    for (qsizetype i = position; i < existing.size(); ++i) result << existing.at(i);
    return result;
}
