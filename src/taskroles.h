// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QAbstractItemModel>

// Plasma supplies numeric role IDs at runtime. Index them by name once per
// model binding, keeping each model's mapping independent of the others.
inline QHash<QByteArray, int> taskRoleIds(const QAbstractItemModel *model)
{
    QHash<QByteArray, int> ids;
    if (!model) return ids;
    const auto roles = model->roleNames();
    ids.reserve(roles.size());
    for (auto it = roles.cbegin(); it != roles.cend(); ++it) ids.insert(it.value(), it.key());
    return ids;
}

// A native menu or preview tracks one top-level row and its grouped children.
// Never infer identity from the numeric row saved when the popup opened.
inline bool affectsTask(const QModelIndex &target, const QModelIndex &first, const QModelIndex &last)
{
    if (!target.isValid() || !first.isValid() || !last.isValid()) return true;
    const auto parent = first.parent();
    return parent.isValid() ? parent == target : first.row() <= target.row() && target.row() <= last.row();
}
