// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <algorithm>
#include <KCoreDirLister>
#include <KIO/PreviewJob>
#include <QCollator>
#include <QIcon>
#include <QPointer>
#include <QTimer>

// Lives only while a preview is open. Fetch thumbnails for the visible prefix.
class FolderContents : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
public:
    FolderContents() {
        m_update.setSingleShot(true);
        connect(&m_lister, &KCoreDirLister::completed, this, &FolderContents::schedule);
        connect(&m_lister, &KCoreDirLister::itemsDeleted, this, &FolderContents::schedule);
        connect(&m_lister, &KCoreDirLister::refreshItems, this, &FolderContents::schedule);
        connect(&m_update, &QTimer::timeout, this, &FolderContents::refresh);
    }
    ~FolderContents() override { if (m_job) m_job->kill(); }
    int count() const { return m_count; }
    QVariantList entries() const { return m_entries; }
    Q_INVOKABLE void list(const QUrl &url) {
        if (url.isLocalFile() && !url.toLocalFile().isEmpty()) m_lister.openUrl(url);
    }
    Q_INVOKABLE void setLimit(int limit, bool thumbnails) {
        if (limit == m_limit && thumbnails == m_thumbnails) return;
        m_limit = limit;
        m_thumbnails = thumbnails;
        schedule();
    }
Q_SIGNALS:
    void changed();
private:
    void schedule() { m_update.start(0); }
    void refresh() {
        if (m_job) m_job->kill();
        auto files = m_lister.items();
        m_count = files.size();
        const int shown = std::min(m_limit, m_count);
        QCollator order;
        order.setNumericMode(true);
        order.setCaseSensitivity(Qt::CaseInsensitive);
        std::partial_sort(files.begin(), files.begin()+shown, files.end(), [&](const auto &a, const auto &b) {
            if (a.isDir() != b.isDir()) return a.isDir();
            return order.compare(a.name(), b.name()) < 0;
        });
        files.resize(shown);
        m_entries.clear();
        for (const auto &item : std::as_const(files))
            m_entries.append(QVariantMap{{"url", item.url()}, {"name", item.text()}, {"icon", item.iconName()}});
        Q_EMIT changed();
        if (!m_thumbnails || files.isEmpty()) return;
        m_job = KIO::filePreview(files, QSize(96,96));
        connect(m_job, &KIO::PreviewJob::gotPreview, this, [this](const KFileItem &file, const QPixmap &pixmap) {
            for (auto &value : m_entries) {
                auto row = value.toMap();
                if (row.value("url").toUrl() != file.url()) continue;
                row["icon"] = QIcon(pixmap);
                value = row;
                Q_EMIT changed();
                break;
            }
        });
    }
    KCoreDirLister m_lister;
    QTimer m_update;
    QPointer<KIO::PreviewJob> m_job;
    QVariantList m_entries;
    int m_count = 0;
    int m_limit = 0;
    bool m_thumbnails = false;
};
