// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QUrl>
#include <QVariantMap>

class QWindow;

void handleFolderDrop(const QList<QUrl> &urls, const QUrl &directory, const QVariantMap &context, QWindow *window);
