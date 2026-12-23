// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QSortFilterProxyModel>
#include <QSet>
#include <QConcatenateTablesProxyModel>
#include <QStandardItemModel>
#include <QPointer>
#include "modulemanager.h"

// The view uses visual rows; all KDE requests still use native model indices.
class TaskRows : public QSortFilterProxyModel
{
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *taskModel READ taskModel WRITE setTaskModel NOTIFY taskModelChanged)
    Q_PROPERTY(QVariantList desktopIds MEMBER m_desktops NOTIFY desktopsChanged)
    Q_PROPERTY(QVariantMap activityNames MEMBER m_activities NOTIFY activitiesChanged)
public:
    explicit TaskRows(ModuleManager *modules);
    ~TaskRows() override;
    QAbstractItemModel *taskModel() const { return m_tasks; }
    void setTaskModel(QAbstractItemModel *model);
    void setStacks(const QVariantList &stacks);
    Q_INVOKABLE int launcherRow(const QUrl &url) const;
    void setLayout(const QVariantMap &zones);
    Q_INVOKABLE int nativeRow(int row) const;
    Q_INVOKABLE QVariantMap settingsForRow(int row) const;
    Q_INVOKABLE int visualRow(int nativeRow) const;
    QHash<int, QByteArray> roleNames() const override;
    QVariant data(const QModelIndex &index, int role) const override;
Q_SIGNALS:
    void taskModelChanged();
    void desktopsChanged();
    void activitiesChanged();
private:
    bool filterAcceptsRow(int row, const QModelIndex &parent) const override;
    bool lessThan(const QModelIndex &left, const QModelIndex &right) const override;
    bool pinned(const QModelIndex &index) const;
    void updateRoles();
    void queueRefresh();
    void scheduleRefresh();
    QVariantMap candidate(const QModelIndex &index, const QString &id) const;
    void refresh();
    void applyEntries();
    QString keyFor(const QModelIndex &source) const;
    int zone(const QModelIndex &source) const;
    void queueLayoutRoles();
    ModuleManager *m_modules;
    QStandardItemModel m_generic;
    QConcatenateTablesProxyModel m_join;
    QPointer<QAbstractItemModel> m_tasks;
    QString block(const QModelIndex &source) const;
    QStringList m_blocks{"#pinned"};
    bool m_hasSeparators = false;
    QHash<QString, int> m_zones;
    QHash<QString, QString> m_owners;
    bool m_layoutRolesPending = false;
    QList<QMetaObject::Connection> m_connections;
    QHash<QPersistentModelIndex, QString> m_ids;
    QHash<QString, int> m_order;
    QHash<QByteArray, int> m_roles;
    QSet<int> m_membershipRoles;
    QSet<int> m_candidateRoles;
    QSet<int> m_stackStateRoles;
    QVariantList m_desktops;
    QVariantMap m_activities;
    quint64 m_serial = 0;
    QString launcherKey(const QModelIndex &source) const;
    QVariantList m_stacks;
    QHash<QString, QVariantMap> m_stackByLauncher;
    QHash<QPersistentModelIndex, QVariantMap> m_stackLeaders;
    QSet<QPersistentModelIndex> m_stackHidden;
    void refreshStacks();
    bool m_hasPins = false;
    bool m_pending = false;
    bool m_rebuild = false;
    bool m_stacksPending = false;
    QList<int> m_candidatePositions;
    QSet<int> m_dirtyRows;
};
