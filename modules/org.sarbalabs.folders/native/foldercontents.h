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
        m_previews.setSingleShot(true);
        connect(&m_previews, &QTimer::timeout, this, &FolderContents::changed);
        connect(&m_lister, &KCoreDirLister::canceled, this, &FolderContents::clear);
        connect(&m_lister, &KCoreDirLister::completed, this, &FolderContents::schedule);
        connect(&m_lister, &KCoreDirLister::itemsDeleted, this, &FolderContents::schedule);
        connect(&m_lister, &KCoreDirLister::refreshItems, this, &FolderContents::schedule);
        connect(&m_update, &QTimer::timeout, this, &FolderContents::refresh);
    }
    ~FolderContents() override {
        // The lister outlives the timers and entries during member teardown.
        m_lister.disconnect(this);
        stopPreviews();
    }
    int count() const { return m_count; }
    QVariantList entries() const { return m_entries; }
    Q_INVOKABLE void list(const QUrl &url) {
        // A popup can be reused. Invalidate all clickable rows before KIO
        // starts a new listing, including when the new target is unavailable.
        m_lister.stop();
        clear();
        if (url.isLocalFile() && !url.toLocalFile().isEmpty()) {
            m_active = true;
            if (!m_lister.openUrl(url)) clear();
        }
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
    void stopPreviews() {
        m_previews.stop();
        if (!m_job) return;
        m_job->disconnect(this);
        m_job->kill();
        m_job = nullptr;
    }
    void clear() {
        m_active = false;
        m_update.stop();
        stopPreviews();
        if (!m_count && m_entries.isEmpty()) return;
        m_entries.clear();
        m_count = 0;
        Q_EMIT changed();
    }
    void schedule() { if (m_active) m_update.start(0); }
    void refresh() {
        if (!m_active) return;
        stopPreviews();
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
                // Several previews can finish in one frame. Publishing them
                // must never restart the listing or request them again.
                if (!m_previews.isActive()) m_previews.start(16);
                break;
            }
        });
    }
    KCoreDirLister m_lister;
    QTimer m_update;
    QTimer m_previews;
    bool m_active = false;
    QPointer<KIO::PreviewJob> m_job;
    QVariantList m_entries;
    int m_count = 0;
    int m_limit = 0;
    bool m_thumbnails = false;
};
