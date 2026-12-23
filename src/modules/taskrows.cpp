// SPDX-License-Identifier: GPL-2.0-or-later
#include "taskrows.h"
#include "taskroles.h"
#include <QDateTime>
#include <QIcon>
#include <KService>
#include <QUrl>
#include <algorithm>
#include <utility>

static constexpr int nativeRowRole = Qt::UserRole + 65536;

static constexpr int moduleEntryRole = nativeRowRole + 1;
static constexpr int separatorRole = nativeRowRole + 2;
static constexpr int zoneRole = nativeRowRole + 3;
static constexpr int blockRole = nativeRowRole + 4;

static constexpr int stackRole = nativeRowRole + 5;

static QString entryKey(const QVariantMap &entry)
{
    const auto ref = entry.value("taskRef").toString();
    return ref.isEmpty() ? entry.value("moduleId").toString() + '/' + entry.value("id").toString() : ref;
}

TaskRows::TaskRows(ModuleManager *modules) : m_modules(modules)
{
    connect(modules, &ModuleManager::entriesChanged, this, &TaskRows::applyEntries);
    connect(this, &TaskRows::desktopsChanged, this, &TaskRows::queueRefresh);
    connect(this, &TaskRows::activitiesChanged, this, &TaskRows::queueRefresh);
    m_generic.setColumnCount(1);
    m_join.addSourceModel(&m_generic);
    connect(this, &QAbstractItemModel::rowsInserted, this, &TaskRows::queueLayoutRoles);
    connect(this, &QAbstractItemModel::rowsRemoved, this, &TaskRows::queueLayoutRoles);
    connect(this, &QAbstractItemModel::layoutChanged, this, &TaskRows::queueLayoutRoles);
    sort(0);
}

TaskRows::~TaskRows()
{
    QSortFilterProxyModel::setSourceModel(nullptr);
}

void TaskRows::setTaskModel(QAbstractItemModel *model)
{
    if (model == m_tasks) return;
    QSortFilterProxyModel::setSourceModel(nullptr);
    if (m_tasks) m_join.removeSourceModel(m_tasks);
    m_tasks = model;
    for (const auto &connection : std::as_const(m_connections)) disconnect(connection);
    m_connections.clear();
    m_ids.clear();
    m_stackHidden.clear();
    m_stackLeaders.clear();
    updateRoles();
    if (model) {
        m_join.addSourceModel(model);
        m_connections << connect(model, &QAbstractItemModel::rowsInserted, this, &TaskRows::queueRefresh)
            << connect(model, &QAbstractItemModel::rowsRemoved, this, &TaskRows::queueRefresh)
            << connect(model, &QAbstractItemModel::rowsMoved, this, &TaskRows::queueRefresh)
            << connect(model, &QAbstractItemModel::modelReset, this, [this] {
                updateRoles();
                queueRefresh();
            })
            << connect(model, &QAbstractItemModel::layoutChanged, this, &TaskRows::queueRefresh)
            << connect(model, &QAbstractItemModel::dataChanged, this,
                [this](const QModelIndex &first, const QModelIndex &last, const QList<int> &roles) {
                    const auto parent = first.parent();
                    const auto affects = [&](const QSet<int> &watched) {
                        return roles.isEmpty() || std::any_of(roles.cbegin(), roles.cend(),
                            [&](int role) { return watched.contains(role); });
                    };
                    // A late Wayland app identity can change launcher matching
                    // even if the model doesn't name the derived HasLauncher role.
                    if (!parent.isValid() && affects(m_membershipRoles)) {
                        queueRefresh();
                        return;
                    }
                    if (!m_stackByLauncher.isEmpty() && affects(m_stackStateRoles)) m_stacksPending = true;

                    // Plasma may update LastActivated but only announce IsActive.
                    // Group members contribute their parent's activation date.
                    const int active = m_roles.value("IsActive", -1);
                    const bool changed = !parent.isValid() && affects(m_candidateRoles);
                    if (!m_rebuild && (changed || roles.contains(active) || roles.isEmpty())) {
                        for (int row = first.row(); row <= last.row(); ++row) {
                            const int native = parent.isValid() ? parent.row() : row;
                            if (m_candidatePositions.value(native, -1) < 0) continue;
                            if (changed || roles.isEmpty() || m_tasks->index(row, 0, parent).data(active).toBool())
                                m_dirtyRows.insert(native);
                        }
                    }
                    if (m_stacksPending || !m_dirtyRows.isEmpty()) scheduleRefresh();
                });
    }
    QSortFilterProxyModel::setSourceModel(model ? &m_join : nullptr);
    Q_EMIT taskModelChanged();
    queueRefresh();
}

void TaskRows::updateRoles()
{
    m_roles = taskRoleIds(m_tasks);
    m_membershipRoles.clear();
    m_candidateRoles = {Qt::DisplayRole, Qt::DecorationRole};
    m_stackStateRoles.clear();
    for (const auto key : {"IsLauncher", "HasLauncher", "AppId", "LauncherUrl", "LauncherUrlWithoutIcon"}) {
        if (m_roles.contains(key)) m_membershipRoles.insert(m_roles.value(key));
    }
    for (const auto key : {"AppName", "Activities",
                           "VirtualDesktops", "IsOnAllVirtualDesktops", "LastActivated"}) {
        if (m_roles.contains(key)) m_candidateRoles.insert(m_roles.value(key));
    }
    for (const auto key : {"IsWindow", "IsActive", "IsMinimized", "IsDemandingAttention",
                           "WinIdList", "LauncherUrlWithoutIcon", "LauncherUrl"}) {
        if (m_roles.contains(key)) m_stackStateRoles.insert(m_roles.value(key));
    }
}

bool TaskRows::pinned(const QModelIndex &index) const
{
    return index.data(m_roles.value("IsLauncher", -1)).toBool() || index.data(m_roles.value("HasLauncher", -1)).toBool();
}

void TaskRows::queueRefresh()
{
    m_rebuild = true;
    scheduleRefresh();
}

void TaskRows::scheduleRefresh()
{
    if (m_pending) return;
    m_pending = true;
    QMetaObject::invokeMethod(this, &TaskRows::refresh, Qt::QueuedConnection);
}

QVariantMap TaskRows::candidate(const QModelIndex &index, const QString &id) const
{
    const auto role = [&](const char *key) { return index.data(m_roles.value(key, -1)); };
    const auto title = index.data().toString();
    QString name = role("AppName").toString();
    if (name.isEmpty()) name = title;
    if (name.isEmpty()) name = role("AppId").toString();
    QString icon = qvariant_cast<QIcon>(index.data(Qt::DecorationRole)).name();
    if (icon.isEmpty()) icon = "application-x-executable";
    int desktop = m_desktops.size();
    for (const auto &value : role("VirtualDesktops").toList()) {
        const int pos = m_desktops.indexOf(value);
        if (pos >= 0) desktop = std::min(desktop, pos);
    }
    QStringList activities;
    for (const auto &activity : role("Activities").toStringList())
        activities << m_activities.value(activity, activity).toString();
    activities.sort();
    const auto activated = role("LastActivated").toDateTime();
    return {{"id", id}, {"name", name.isEmpty() ? icon : name}, {"icon", icon},
        {"title", title}, {"desktop", role("IsOnAllVirtualDesktops").toBool() ? -1 : desktop},
        {"activity", activities.join(", ")}, {"lastActivated", activated.isValid() ? activated.toMSecsSinceEpoch() : 0}};
}

void TaskRows::refresh()
{
    m_pending = false;
    const bool rebuild = std::exchange(m_rebuild, false);
    const auto dirty = std::exchange(m_dirtyRows, {});
    if (std::exchange(m_stacksPending, false) || rebuild) refreshStacks();
    if (m_rebuild) return; // A stack observer changed the source during notification.

    // Numeric positions are valid only until the next structural change.
    // A queued rebuild always supersedes earlier title/activation updates.
    if (!rebuild) {
        if (!m_tasks || dirty.isEmpty()) return;
        auto candidates = m_modules->taskCandidates();
        for (int row : dirty) {
            const auto index = m_tasks->index(row, 0);
            const int pos = m_candidatePositions.at(row);
            candidates[pos] = candidate(index, m_ids.value(index));
        }
        m_modules->setTaskCandidates(candidates);
        return;
    }
    QHash<QPersistentModelIndex, QString> ids;
    QVariantList candidates;
    bool hasPins = false;
    m_candidatePositions.fill(-1, m_tasks ? m_tasks->rowCount() : 0);
    for (int row = 0; row < m_candidatePositions.size(); ++row) {
        const auto index = m_tasks->index(row, 0);
        if (pinned(index)) { hasPins = true; continue; }
        auto id = m_ids.value(index);
        if (id.isEmpty()) id = QString::number(++m_serial);
        ids.insert(index, id);
        m_candidatePositions[row] = candidates.size();
        candidates.append(candidate(index, id));
    }
    const bool membershipChanged = m_hasPins != hasPins || m_ids != ids;
    m_hasPins = hasPins;
    m_ids.swap(ids);
    m_modules->setTaskCandidates(candidates);
    if (membershipChanged && m_hasSeparators) applyEntries();
    // Source rows may have shifted without changing the module entry order.
    if (rowCount()) Q_EMIT dataChanged(index(0, 0), index(rowCount()-1, 0), {nativeRowRole});
}

void TaskRows::applyEntries()
{
    QHash<QString, int> order;
    QHash<QString, QString> owners;
    QList<QVariantMap> generic;
    for (const auto &value : m_modules->entries()) {
        const auto entry = value.toMap();
        const auto key = entryKey(entry);
        if (order.contains(key)) continue;
        order.insert(key, order.size());
        owners.insert(key, entry.value("moduleId").toString());
        if (entry.value("taskRef").toString().isEmpty()) generic.append(entry);
    }
    // A separator needs real content on both sides in dock order. The view
    // resolves the remaining question of physical contact between zones.
    QSet<QString> populated;
    for (const auto &entry : std::as_const(generic)) populated.insert(entry.value("moduleId").toString());
    for (const auto &ref : std::as_const(m_ids)) populated.insert(owners.value(ref));
    if (m_hasPins) populated.insert(QStringLiteral("#pinned"));
    // Keep the first configured divider between consecutive populated blocks,
    // even across zone boundaries. An empty module does not interrupt a run.
    bool hasContent = false;
    QString divider;
    for (const auto &id : std::as_const(m_blocks)) {
        if (populated.contains(id)) {
            if (!divider.isEmpty()) {
                QVariantMap entry{{"moduleId", divider}, {"id", divider}, {"separator", true}};
                generic.append(entry);
                owners.insert(entryKey(entry), divider);
                divider.clear();
            }
            hasContent = true;
        } else if (hasContent && divider.isEmpty() && id.startsWith("#separator-")) {
            divider = id;
        }
    }
    const bool reordered = order != m_order || owners != m_owners;
    m_order.swap(order);
    m_owners.swap(owners);
    // Generic entries have no TasksModel index. Keep regular task delegates
    // alive when a provider only changes its label, icon or action state.
    while (m_generic.rowCount() > generic.size()) m_generic.removeRow(m_generic.rowCount()-1);
    for (int i = 0; i < generic.size(); ++i) {
        if (i == m_generic.rowCount()) {
            auto *item = new QStandardItem;
            item->setData(generic[i], moduleEntryRole);
            m_generic.appendRow(item);
        } else m_generic.setData(m_generic.index(i, 0), generic[i], moduleEntryRole);
    }
    if (reordered) { invalidate(); queueLayoutRoles(); }
}

static QString launcherIdentity(const QUrl &url)
{
    if (url.isLocalFile()) {
        const auto service = KService::serviceByDesktopPath(url.toLocalFile());
        if (service) return service->storageId();
    }
    return url.scheme() == "applications" ? url.path() : url.toString(QUrl::FullyEncoded);
}

QString TaskRows::launcherKey(const QModelIndex &source) const
{
    auto url = source.data(m_roles.value("LauncherUrlWithoutIcon", -1)).toUrl();
    if (url.isEmpty()) url = source.data(m_roles.value("LauncherUrl", -1)).toUrl();
    return launcherIdentity(url);
}

int TaskRows::launcherRow(const QUrl &url) const
{
    const auto key = launcherIdentity(url);
    for (int i = 0; m_tasks && i < m_tasks->rowCount(); ++i)
        if (launcherKey(m_tasks->index(i, 0)) == key) return i;
    return -1;
}

void TaskRows::setStacks(const QVariantList &stacks)
{
    if (m_stacks == stacks) return;
    m_stacks = stacks;
    m_stackByLauncher.clear();
    for (const auto &value : stacks) {
        const auto stack = value.toMap();
        for (const auto &member : stack.value("members").toStringList())
            m_stackByLauncher.insert(launcherIdentity(QUrl(member)), stack);
    }
    refreshStacks();
}

void TaskRows::refreshStacks()
{
    QHash<QPersistentModelIndex, QVariantMap> leaders;
    QSet<QPersistentModelIndex> hidden;
    QHash<QString, QPersistentModelIndex> representatives;
    // A stack keeps its launcher anchor, but its indicator represents all
    // member windows, including native grouped children and minimized windows.
    struct Windows {
        QVariantList rows;
        QStringList ids;
        QVariantList minimized;
        int count = 0;
        int active = -1;
        bool allMinimized = true;
        bool attention = false;
    };
    QHash<QString, Windows> windows;
    for (int i = 0; !m_stackByLauncher.isEmpty() && m_tasks && i < m_tasks->rowCount(); ++i) {
        const auto row = m_tasks->index(i, 0);
        if (!pinned(row)) continue;
        const auto key = launcherKey(row);
        const auto stack = m_stackByLauncher.constFind(key);
        if (stack == m_stackByLauncher.cend()) continue;
        const auto id = stack->value("id").toString();
        const auto ids = row.data(m_roles.value("WinIdList", -1)).toList();
        auto &state = windows[id];
        if (!ids.isEmpty()) {
            state.rows.append(i);
            for (const auto &win : ids) state.ids.append(win.toString());
        }
        const int children = m_tasks->rowCount(row);
        const int count = children ? children : std::max(int(ids.size()), int(row.data(m_roles.value("IsWindow", -1)).toBool()));
        for (int j = 0; j < count; ++j) {
            const auto window = children ? m_tasks->index(j, 0, row) : row;
            const bool minimized = window.data(m_roles.value("IsMinimized", -1)).toBool();
            if (window.data(m_roles.value("IsActive", -1)).toBool()) state.active = state.count;
            state.allMinimized &= minimized;
            state.attention |= window.data(m_roles.value("IsDemandingAttention", -1)).toBool();
            if (state.minimized.size() < 8) state.minimized.append(minimized);
            ++state.count;
        }
        if (representatives.contains(id)) {
            const auto previous = representatives.value(id);
            const auto anchor = launcherIdentity(stack->value("anchor").toUrl());
            if (key != anchor || launcherKey(previous) == anchor) {
                hidden.insert(row);
                continue;
            }
            hidden.insert(previous);
            leaders.remove(previous);
        }
        representatives.insert(id, row);
        leaders.insert(row, *stack);
    }
    for (auto it = representatives.cbegin(); it != representatives.cend(); ++it) {
        auto &group = leaders[it.value()];
        const auto &state = windows[it.key()];
        group["windowRows"] = state.rows;
        group["windowIds"] = state.ids;
        group["windowCount"] = state.count;
        group["activeIndex"] = state.active;
        group["minimizedWindows"] = state.minimized;
        group["allMinimized"] = state.count > 0 && state.allMinimized;
        group["attention"] = state.attention;
    }
    if (leaders == m_stackLeaders && hidden == m_stackHidden) return;
    const bool membershipChanged = hidden != m_stackHidden;
    m_stackHidden.swap(hidden);
    m_stackLeaders.swap(leaders);
    if (membershipChanged) invalidate();
    if (rowCount()) Q_EMIT dataChanged(index(0, 0), index(rowCount()-1, 0), {stackRole});
}

void TaskRows::setLayout(const QVariantMap &zones)
{
    QStringList blocks;
    bool hasSeparators = false;
    QHash<QString, int> positions;
    int zone = -1;
    for (const auto key : {"left", "center", "right"}) {
        for (const auto &id : zones.value(key).toStringList()) {
            blocks.append(id);
            positions.insert(id, zone);
            if (id.startsWith("#separator-")) hasSeparators = true;
        }
        ++zone;
    }
    if (blocks == m_blocks && positions == m_zones) return;
    m_blocks.swap(blocks);
    m_zones.swap(positions);
    m_hasSeparators = hasSeparators;
    applyEntries();
    invalidate();
    queueLayoutRoles();
}

QString TaskRows::keyFor(const QModelIndex &source) const
{
    return source.model() == &m_generic ? entryKey(source.data(moduleEntryRole).toMap()) : m_ids.value(source);
}

QString TaskRows::block(const QModelIndex &source) const
{
    if (source.model() != &m_generic && pinned(source)) return QStringLiteral("#pinned");
    return m_owners.value(keyFor(source));
}

int TaskRows::zone(const QModelIndex &source) const
{
    const auto id = block(source);
    return m_zones.value(id, id == QLatin1String("#pinned") ? 0 : 1);
}

bool TaskRows::filterAcceptsRow(int row, const QModelIndex &parent) const
{
    if (parent.isValid()) return false;
    const auto source = m_join.mapToSource(m_join.index(row, 0));
    return !m_stackHidden.contains(source) && (source.model() == &m_generic || pinned(source) || m_order.contains(keyFor(source)));
}

bool TaskRows::lessThan(const QModelIndex &left, const QModelIndex &right) const
{
    const auto a = m_join.mapToSource(left), b = m_join.mapToSource(right);
    const int az = zone(a), bz = zone(b);
    if (az != bz) return az < bz;
    const auto ab = block(a), bb = block(b);
    if (ab != bb) {
        const auto ai = m_blocks.indexOf(ab), bi = m_blocks.indexOf(bb);
        if (ai != bi) return ai < bi;
    }
    if (ab == QLatin1String("#pinned")) return a.row() < b.row();
    return m_order.value(keyFor(a)) < m_order.value(keyFor(b));
}

int TaskRows::nativeRow(int row) const
{
    const auto source = m_join.mapToSource(mapToSource(index(row, 0)));
    return source.model() == m_tasks ? source.row() : -1;
}

QVariantMap TaskRows::settingsForRow(int row) const
{
    const auto source = m_join.mapToSource(mapToSource(index(row, 0)));
    if (!source.isValid()) return {};
    return m_modules->metadata(block(source));
}

int TaskRows::visualRow(int nativeRow) const
{
    return m_tasks ? mapFromSource(m_join.mapFromSource(m_tasks->index(nativeRow, 0))).row() : -1;
}

QHash<int, QByteArray> TaskRows::roleNames() const
{
    auto roles = m_tasks ? m_tasks->roleNames() : QAbstractItemModel::roleNames();
    roles.insert(stackRole, "launcherStack");
    roles.insert(nativeRowRole, "nativeTaskRow");
    roles.insert(moduleEntryRole, "moduleEntry");
    roles.insert(blockRole, "dockBlock");
    roles.insert(zoneRole, "dockZone");
    roles.insert(separatorRole, "isSeparator");
    return roles;
}

void TaskRows::queueLayoutRoles()
{
    if (m_layoutRolesPending) return;
    m_layoutRolesPending = true;
    QMetaObject::invokeMethod(this, [this] {
        m_layoutRolesPending = false;
        if (rowCount()) Q_EMIT dataChanged(index(0, 0), index(rowCount()-1, 0), {separatorRole, nativeRowRole, zoneRole, blockRole});
    }, Qt::QueuedConnection);
}

QVariant TaskRows::data(const QModelIndex &idx, int role) const
{
    if (!idx.isValid()) return {};
    const auto source = m_join.mapToSource(mapToSource(idx));
    if (role == stackRole) {
        const auto stack = m_stackLeaders.constFind(source);
        return stack == m_stackLeaders.cend() ? QVariant{} : QVariant(*stack);
    }
    if (role == blockRole) return block(source);
    if (role == zoneRole) return zone(source);
    if (role == nativeRowRole) return source.model() == m_tasks ? source.row() : -1;
    if (role == separatorRole) return source.model() == &m_generic && source.data(moduleEntryRole).toMap().value("separator").toBool();
    if (source.model() == &m_generic) {
        if (role == moduleEntryRole) return source.data(moduleEntryRole);
        if (role != Qt::DisplayRole && role != Qt::DecorationRole) return {};
        const auto entry = source.data(moduleEntryRole).toMap();
        return entry.value(role == Qt::DisplayRole ? "name" : "icon");
    }
    return role == moduleEntryRole ? QVariant{} : source.data(role);
}
