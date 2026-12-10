// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QDrag>
#include <QGuiApplication>
#include <QIcon>
#include <QMimeData>
#include <QQuickWindow>

// The popup or its delegate may disappear during the native drag's nested
// event loop. Capture the offer by value and unwind the QML handler first.
template<typename PrepareMime>
inline void queueUrlDrag(QQuickWindow *window, const QIcon &icon, Qt::DropActions actions, PrepareMime prepareMime)
{
    const auto image = icon.pixmap(QSize(32, 32), window->devicePixelRatio());
    QMetaObject::invokeMethod(window, [window, actions, prepareMime, image] {
        if (!window->isVisible()) return;
        auto *drag = new QDrag(qGuiApp);
        auto *mime = new QMimeData;
        prepareMime(mime);
        drag->setMimeData(mime);
        drag->setPixmap(image);
        drag->setHotSpot(QPoint(16, 16));
        drag->exec(actions, Qt::CopyAction);
    }, Qt::QueuedConnection);
}

// Native launcher offers are copy-only. An optional marker identifies the origin.
inline void startLauncherDrag(QQuickWindow *window, const QUrl &url, const QString &iconName, const QString &format)
{
    const auto icon = QIcon::fromTheme(iconName, QIcon::fromTheme(QStringLiteral("application-x-executable")));
    queueUrlDrag(window, icon, Qt::CopyAction, [url, format](QMimeData *mime) {
        mime->setUrls({url});
        mime->setData(QStringLiteral("application/x-pnd-launcher"), QByteArrayLiteral("1"));
        if (!format.isEmpty()) mime->setData(format, url.path().toUtf8());
    });
}
