// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <KApplicationTrader>
#include <QCollator>
#include <algorithm>

// The application picker and the menu's All Applications page use the same
// visibility and collation rules. Category order and drop validation differ.
inline KService::List visibleApplications()
{
    auto services = KApplicationTrader::query([](const KService::Ptr &service) {
        return service->isApplication() && !service->noDisplay() && service->showInCurrentDesktop();
    });
    QCollator collator;
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(services.begin(), services.end(), [&](const auto &a, const auto &b) {
        return collator.compare(a->name(), b->name()) < 0;
    });
    return services;
}
