// SPDX-License-Identifier: GPL-2.0-or-later
#include "foldercontents.h"
#include "urldrag.h"
#include <KUrlMimeData>
#include <KIO/ApplicationLauncherJob>
#include <KService>
#include <QQmlExtensionPlugin>
#include <qqml.h>
#include <QFileSystemWatcher>
#include <QTimer>
#include <QDir>
#include <QFileDialog>
#include <KDesktopFile>
#include <KFileItem>
#include <KIconDialog>
#include "folderdrop.h"
#include <KIO/OpenUrlJob>
#include <KIO/JobUiDelegateFactory>

class FolderTools : public QObject
{
    Q_OBJECT
    QFileSystemWatcher watcher;
    QTimer updates;
public:
    FolderTools()
    {
        // Limit metadata rescans during long copies without delaying them
        // indefinitely while the watched directory keeps changing.
        updates.setSingleShot(true);
        connect(&updates, &QTimer::timeout, this, &FolderTools::metadataChanged);
        const auto schedule = [this] { if (!updates.isActive()) updates.start(100); };
        connect(&watcher, &QFileSystemWatcher::directoryChanged, this, schedule);
        connect(&watcher, &QFileSystemWatcher::fileChanged, this, schedule);
    }
    Q_INVOKABLE QString directory(const QUrl &url) const
    {
        if (!url.isLocalFile()) return {};
        const QFileInfo info(url.toLocalFile());
        return info.isDir() ? QUrl::fromLocalFile(QDir::cleanPath(info.absoluteFilePath())).toString(QUrl::FullyEncoded) : QString();
    }
    Q_INVOKABLE QVariantMap describe(const QUrl &url) const
    {
        const QString path = url.toLocalFile();
        const QFileInfo info(path);
        QString icon;
        const QString desktop = QDir(path).filePath(".directory");
        if (QFileInfo::exists(desktop)) {
            icon = KDesktopFile(desktop).readIcon();
            if (!icon.isEmpty() && QDir::isRelativePath(icon)) {
                const QString relativeFile = QDir(path).absoluteFilePath(icon);
                if (QFileInfo(relativeFile).isFile()) icon = relativeFile;
            }
        }
        if (icon.isEmpty() && info.isDir()) icon = KFileItem(url).iconName();
        return {{"name", info.fileName().isEmpty() ? path : info.fileName()},
                {"icon", icon.isEmpty() ? QStringLiteral("folder") : icon},
                {"path", path}, {"available", info.isDir()}};
    }
    // Watch metadata and its directory so atomic replacements and newly created
    // .directory files also refresh the displayed icon.
    Q_INVOKABLE void watch(const QList<QUrl> &urls)
    {
        QSet<QString> wanted;
        for (const auto &url : urls) {
            const QString path = url.toLocalFile();
            if (!url.isLocalFile() || path.isEmpty()) continue;
            if (!QFileInfo(path).isDir()) {
                // Keep disconnected or renamed shortcuts. Watch the nearest
                // existing parent to pick up a re-created directory.
                QString parent = QFileInfo(path).absolutePath();
                while (!QFileInfo(parent).isDir()) parent = QFileInfo(parent).absolutePath();
                wanted.insert(parent);
                continue;
            }
            wanted.insert(path);
            const QString desktop = QDir(path).filePath(".directory");
            if (QFileInfo::exists(desktop)) wanted.insert(desktop);
        }
        const auto paths = watcher.directories() + watcher.files();
        for (const auto &path : paths)
            if (!wanted.remove(path)) watcher.removePath(path);
        if (!wanted.isEmpty()) watcher.addPaths(wanted.values());
    }
    Q_INVOKABLE void open(const QUrl &url)
    {
        if (directory(url).isEmpty()) return;
        auto *job = new KIO::OpenUrlJob(url, QStringLiteral("inode/directory"));
        job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        job->start();
    }
    Q_INVOKABLE void dragItem(QQuickWindow *window, const QUrl &url, const QVariant &decoration)
    {
        if (!window || !url.isLocalFile()) return;
        const QFileInfo info(url.toLocalFile());
        if (!info.exists() && !info.isSymLink()) return;
        auto icon = qvariant_cast<QIcon>(decoration);
        if (icon.isNull()) icon = QIcon::fromTheme(decoration.toString(),
            QIcon::fromTheme(info.isDir() ? QStringLiteral("folder") : QStringLiteral("unknown")));
        queueUrlDrag(window, icon, Qt::CopyAction | Qt::MoveAction | Qt::LinkAction, [url](QMimeData *mime) {
            mime->setUrls({url});
            KUrlMimeData::exportUrlsToPortal(mime);
        });
    }
    Q_INVOKABLE void openItem(const QUrl &url)
    {
        if (!url.isLocalFile() || !QFileInfo::exists(url.toLocalFile())) return;
        auto *job = new KIO::OpenUrlJob(url);
        job->setRunExecutables(false);
        job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        job->start();
    }
    Q_INVOKABLE void openInDolphin(const QUrl &url)
    {
        if (directory(url).isEmpty()) return;
        const auto dolphin = KService::serviceByDesktopName(QStringLiteral("org.kde.dolphin"));
        if (!dolphin) { open(url); return; }
        auto *job = new KIO::ApplicationLauncherJob(dolphin);
        job->setUrls({url});
        job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        job->start();
    }
    Q_INVOKABLE void dropFiles(const QList<QUrl> &urls, const QUrl &destination, const QVariantMap &context)
    {
        if (urls.isEmpty() || directory(destination).isEmpty()) return;
        auto *window = qobject_cast<QWindow *>(context.value("window").value<QObject *>());
        if (!window) return;
        // Opening a menu inside Qt Quick's drop delivery can destroy its current grabber.
        QMetaObject::invokeMethod(window, [urls, destination, context, window] {
            handleFolderDrop(urls, destination, context, window);
        }, Qt::QueuedConnection);
    }
    Q_INVOKABLE void chooseFolder()
    {
        auto *dialog = new QFileDialog;
        dialog->setFileMode(QFileDialog::Directory);
        dialog->setOption(QFileDialog::ShowDirsOnly);
        dialog->setAttribute(Qt::WA_DeleteOnClose);
        connect(this, &QObject::destroyed, dialog, &QObject::deleteLater);
        connect(dialog, &QFileDialog::urlSelected, this, &FolderTools::folderChosen);
        dialog->open();
    }
    Q_INVOKABLE void chooseIcon(const QString &id, const QString &current)
    {
        auto *dialog = new KIconDialog;
        dialog->setAttribute(Qt::WA_DeleteOnClose);
        dialog->setup(KIconLoader::Desktop, KIconLoader::Any);
        dialog->setSelectedIcon(current);
        connect(this, &QObject::destroyed, dialog, &QObject::deleteLater);
        connect(dialog, &KIconDialog::newIconName, this, [this, id](const QString &name) {
            if (!name.isEmpty()) Q_EMIT iconChosen(id, name);
        });
        dialog->showDialog();
    }
Q_SIGNALS:
    void metadataChanged();
    void folderChosen(const QUrl &url);
    void iconChosen(const QString &id, const QString &name);
};

class FolderPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override { qmlRegisterType<FolderContents>(uri, 1, 0, "FolderContents"); qmlRegisterType<FolderTools>(uri, 1, 0, "FolderTools"); }
};

#include "foldertools.moc"
