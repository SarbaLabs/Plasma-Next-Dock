// SPDX-License-Identifier: GPL-2.0-or-later
#include "folderdrop.h"
#include <KIO/CopyJob>
#include <KIO/MkdirJob>
#include <KIO/FileUndoManager>
#include <KIO/JobUiDelegateFactory>
#include <KLocalizedString>
#include <QDir>
#include <QInputDialog>
#include <QLineEdit>
#include <QRegularExpressionValidator>
#include <QMenu>
#include <QWindow>
#include <algorithm>

static void transfer(Qt::DropAction action, const QList<QUrl> &urls, const QUrl &directory)
{
    KIO::CopyJob *job;
    switch (action) {
    case Qt::MoveAction: job = KIO::move(urls, directory); break;
    case Qt::CopyAction: job = KIO::copy(urls, directory); break;
    case Qt::LinkAction: job = KIO::link(urls, directory); break;
    default: return;
    }
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    KIO::FileUndoManager::self()->recordCopyJob(job);
}

static void moveIntoNewFolder(const QList<QUrl> &urls, const QUrl &directory, QWindow *window)
{
    auto *dialog = new QInputDialog;
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->setInputMode(QInputDialog::TextInput);
    dialog->setWindowTitle(i18n("Move Into New Folder"));
    dialog->setLabelText(i18n("Folder name:"));
    dialog->setTextValue(i18n("New Folder"));
    auto *nameEdit = dialog->findChild<QLineEdit *>();
    // Accept a single new directory name relative to the drop target.
    nameEdit->setValidator(new QRegularExpressionValidator(QRegularExpression(QStringLiteral(R"((?!\.{1,2}$)[^/\x00]+)")), nameEdit));
    dialog->winId();
    dialog->windowHandle()->setTransientParent(window);
    QObject::connect(dialog, &QInputDialog::textValueSelected, dialog, [urls, directory, nameEdit](const QString &name) {
        if (!nameEdit->hasAcceptableInput()) return;
        const QUrl child = QUrl::fromLocalFile(QDir(directory.toLocalFile()).filePath(name));
        auto *mkdir = KIO::mkdir(child);
        mkdir->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, child, mkdir);
        QObject::connect(mkdir, &KJob::result, mkdir, [urls, child](KJob *job) {
            if (!job->error()) transfer(Qt::MoveAction, urls, child);
        });
    });
    dialog->open();
}

void handleFolderDrop(const QList<QUrl> &urls, const QUrl &directory, const QVariantMap &context, QWindow *window)
{
    const int offered = context.value("supported").toInt();
    const int modifiers = context.value("modifiers").toInt() & (Qt::ControlModifier | Qt::ShiftModifier);
    const bool mayCopy = offered & Qt::CopyAction;
    // A link references the original URL. Wayland file offers usually advertise only copy and move.
    const bool mayLink = mayCopy || (offered & Qt::LinkAction);
    const bool mayMove = (offered & Qt::MoveAction) && std::none_of(urls.cbegin(), urls.cend(), [](const QUrl &url) {
        return url.scheme() == QStringLiteral("http") || url.scheme() == QStringLiteral("https");
    });
    if (modifiers) {
        if (modifiers == Qt::ShiftModifier && mayMove) transfer(Qt::MoveAction, urls, directory);
        else if (modifiers == Qt::ControlModifier && mayCopy) transfer(Qt::CopyAction, urls, directory);
        else if (modifiers == (Qt::ControlModifier | Qt::ShiftModifier) && mayLink) transfer(Qt::LinkAction, urls, directory);
        return;
    }

    // Always ask on an unmodified drop, even when the file manager is configured
    // to move silently on the same filesystem.
    auto *menu = new QMenu;
    QObject::connect(menu, &QMenu::aboutToHide, menu, &QObject::deleteLater);
    menu->winId();
    menu->windowHandle()->setTransientParent(window);
    QObject::connect(window, &QObject::destroyed, menu, &QObject::deleteLater);
    auto add = [&](Qt::DropAction action, const QString &icon, const QString &label, QKeyCombination keys, bool allowed) {
        if (!allowed) return;
        const QString hint = QKeySequence(keys).toString(QKeySequence::NativeText);
        menu->addAction(QIcon::fromTheme(icon), label + QLatin1Char('\t') + hint, menu,
                        [=] { transfer(action, urls, directory); });
    };
    add(Qt::MoveAction, QStringLiteral("go-jump"), i18nd("kio6", "&Move Here"), Qt::Key_Shift, mayMove);
    add(Qt::CopyAction, QStringLiteral("edit-copy"), i18nd("kio6", "&Copy Here"), Qt::Key_Control, mayCopy);
    add(Qt::LinkAction, QStringLiteral("edit-link"), i18nd("kio6", "&Link Here"), Qt::CTRL | Qt::Key_Shift, mayLink);

    if (mayMove) {
        menu->addSeparator();
        menu->addAction(QIcon::fromTheme(QStringLiteral("folder-new")), i18n("Move Into New Folder"), menu,
                        [=] { moveIntoNewFolder(urls, directory, window); });
    }
    menu->addSeparator();
    menu->addAction(QIcon::fromTheme(QStringLiteral("process-stop")), i18nd("kio6", "C&ancel")
        + QLatin1Char('\t') + QKeySequence(Qt::Key_Escape).toString(QKeySequence::NativeText));
    menu->popup(context.value("position").toPoint());
}
