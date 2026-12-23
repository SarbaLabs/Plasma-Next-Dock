// SPDX-License-Identifier: GPL-2.0-or-later
#include "modules/modulemanager.h"
#include "settings.h"
#include "modules/taskrows.h"
#include <QStandardItemModel>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QSignalSpy>
#include <QSettings>
#include <QTemporaryDir>
#include <QTest>

class ModuleManagerTest : public QObject
{
    Q_OBJECT
    QTemporaryDir dir;
    const QString id = "org.example.counter";

    QString package(const QString &root, const QString &name) const
    {
        return dir.filePath(root + "/plasma-next-dock/modules/" + name);
    }
    void write(const QString &path, const QByteArray &bytes)
    {
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        QCOMPARE(f.write(bytes), bytes.size());
    }
    void install(const QString &root, const QString &name, int api = 1)
    {
        const QString target = package(root, name);
        QVERIFY(QDir().mkpath(target));
        QFile source(QStringLiteral(MODULE_EXAMPLE) + "/Main.qml");
        QVERIFY(source.open(QIODevice::ReadOnly));
        write(target + "/Main.qml", source.readAll());
        write(target + "/metadata.json", QJsonDocument::fromVariant(QVariantMap{
            {"id", name}, {"name", name}, {"description", "test"}, {"version", root}, {"apiVersion", api}
        }).toJson());
    }
private Q_SLOTS:
    void overridesAndRemoval()
    {
        install("system", id);
        install("user", id);
        const QStringList roots{dir.filePath("user"), dir.filePath("system")};
        QCOMPARE(discoverModules(roots).value(id).metadata.value("version"), "user");
        install("user", id, 42);
        QVERIFY(!discoverModules(roots).contains(id));
        QVERIFY(QDir(package("user", id)).removeRecursively());
        QCOMPARE(discoverModules(roots).value(id).metadata.value("version"), "system");
    }

    void errorsAreLocalToTheirPackage()
    {
        for (const auto &name : {id, QString("syntax"), QString("wrong-root"), QString("missing"), QString("invalid")})
            install("errors", name);
        write(package("errors", "invalid") + "/metadata.json", "{");
        QVERIFY(QFile::remove(package("errors", "missing") + "/Main.qml"));
        write(package("errors", "syntax") + "/Main.qml", "{");
        write(package("errors", "wrong-root") + "/Main.qml", "import QtQml\nQtObject {}");
        const auto catalog = discoverModules({dir.filePath("errors")});
        QCOMPARE(catalog.size(), 3);
        ModuleManager manager(catalog);
        manager.configure({id, "syntax", "wrong-root", "missing"}, {});
        QVERIFY(manager.loaded(id));
        QVERIFY(!manager.loaded("syntax"));
        QVERIFY(!manager.loaded("wrong-root"));
        QCOMPARE(manager.entries().size(), 1);
    }

    void perDockLifecycleAndActions()
    {
        install("actions", id);
        const auto catalog = discoverModules({dir.filePath("actions")});
        ModuleManager first(catalog), second(catalog);
        QSignalSpy changes(&first, &ModuleManager::entriesChanged);
        first.configure({}, {});
        QCOMPARE(changes.count(), 0);
        first.configure({id, id}, {{id, QVariantMap{{"label", "Local"}}}});
        QVERIFY(first.loaded(id));
        QCOMPARE(first.entries().size(), 1);
        QCOMPARE(first.entries().first().toMap().value("name"), "Local (0)");
        QVERIFY(!first.trigger(id, "counter", "reset"));
        QVERIFY(first.activate(id, "counter"));
        QCOMPARE(first.entries().first().toMap().value("name"), "Local (1)");
        second.configure({id}, {});
        QCOMPARE(second.entries().first().toMap().value("name"), "Counter (0)");
        first.configure({id}, {});
        QCOMPARE(first.entries().first().toMap().value("name"), "Counter (1)");
        QVERIFY(first.trigger(id, "counter", "reset"));
        QCOMPARE(first.entries().first().toMap().value("name"), "Counter (0)");
        first.configure({}, {});
        QVERIFY(first.entries().isEmpty());
        QVERIFY(!first.activate(id, "counter"));
        QVERIFY(second.loaded(id));
    }

    void pinnedStacksKeepNativeRows() {
        ModuleManager manager({});
        QStandardItemModel tasks;
        tasks.setItemRoleNames({{Qt::UserRole+1,"IsLauncher"}, {Qt::UserRole+2,"LauncherUrl"}});
        const QStringList pins{"applications:a.desktop","applications:b.desktop","applications:c.desktop"};
        for (const auto &pin : pins) {
            auto *item = new QStandardItem(pin);
            item->setData(true,Qt::UserRole+1);
            item->setData(QUrl(pin),Qt::UserRole+2);
            tasks.appendRow(item);
        }
        TaskRows rows(&manager);
        rows.setTaskModel(&tasks);
        const QVariantMap group{{"id","g"},{"anchor",pins.last()},{"members",QStringList{pins.last(),pins.first()}}};
        rows.setStacks({group});
        QCOMPARE(rows.rowCount(),2);
        QCOMPARE(rows.nativeRow(1),2);
        QCOMPARE(rows.visualRow(0),-1);
        QCOMPARE(rows.launcherRow(QUrl(pins.first())),0);
        QCOMPARE(rows.index(1,0).data(rows.roleNames().key("launcherStack")).toMap().value("id").toString(),"g");
        rows.setStacks({});
        QCOMPARE(rows.rowCount(),3);
    }

    void stackIndicatorTracksOtherMembers()
    {
        enum Role { Launcher = Qt::UserRole + 1, Url, Pinned, Window, Active, Minimized, Attention, Ids };
        ModuleManager manager({});
        QStandardItemModel tasks;
        tasks.setItemRoleNames({{Launcher,"IsLauncher"}, {Url,"LauncherUrl"}, {Pinned,"HasLauncher"},
            {Window,"IsWindow"}, {Active,"IsActive"}, {Minimized,"IsMinimized"},
            {Attention,"IsDemandingAttention"}, {Ids,"WinIdList"}});
        QStringList pins;
        for (const auto &name : {"Dolphin","Kate","Konsole"}) {
            pins << QStringLiteral("applications:%1.desktop").arg(name);
            auto *pin = new QStandardItem;
            pin->setData(true, Launcher);
            pin->setData(QUrl(pins.last()), Url);
            tasks.appendRow(pin);
        }
        TaskRows rows(&manager);
        rows.setTaskModel(&tasks);
        rows.setStacks({QVariantMap{{"id","editors"}, {"anchor",pins.first()}, {"members",pins}}});
        const int role = rows.roleNames().key("launcherStack");
        const auto stack = [&] { return rows.index(0,0).data(role).toMap(); };
        QCOMPARE(stack()["windowCount"].toInt(), 0);
        auto *kate = tasks.item(1);
        kate->setData(false, Launcher);
        kate->setData(true, Pinned);
        kate->setData(true, Window);
        kate->setData(QVariantList{42}, Ids);
        kate->setData(true, Active);
        QTRY_COMPARE(stack()["windowCount"].toInt(), 1);
        QCOMPARE(rows.nativeRow(0), 0);
        QCOMPARE(stack()["activeIndex"].toInt(), 0);
        bool remapped = false;
        const auto native = rows.roleNames().key("nativeTaskRow");
        connect(&rows, &QAbstractItemModel::dataChanged, this,
            [&](const QModelIndex &, const QModelIndex &, const QList<int> &roles) {
                if (roles.contains(native)) remapped = true;
            });
        kate->setData(false, Active);
        kate->setData(true, Minimized);
        QTRY_VERIFY(stack()["allMinimized"].toBool());
        QCOMPARE(stack()["activeIndex"].toInt(), -1);
        QVERIFY(!remapped);

        for (int i = 0; i < 2; ++i) kate->appendRow(new QStandardItem);
        kate->child(0)->setData(true, Minimized);
        kate->child(1)->setData(true, Active);
        QTRY_COMPARE(stack()["windowCount"].toInt(), 2);
        QCOMPARE(stack()["minimizedWindows"].toList(), (QVariantList{true, false}));
        QCOMPARE(stack()["activeIndex"].toInt(), 1);
        kate->child(1)->setData(true, Attention);
        QTRY_VERIFY(stack()["attention"].toBool());
        kate->removeRows(0, 2);
        kate->setData(false, Window);
        kate->setData(QVariantList{}, Ids);
        kate->setData(true, Launcher);
        QTRY_COMPARE(stack()["windowCount"].toInt(), 0);
    }

    void moduleBoundariesAndBlockOrder()
    {
        install("zones", id);
        const QString other = "org.example.second";
        install("zones", other);
        write(package("zones", other) + "/Main.qml", R"(import org.sarbalabs.nextdock.modules 1.0
            DockModule { entries: [{id:"one",name:"One",icon:"folder"}, {id:"two",name:"Two",icon:"folder"}] })");
        ModuleManager manager(discoverModules({dir.filePath("zones")}));
        QStandardItemModel native;
        native.setItemRoleNames({{Qt::DisplayRole, "display"}, {Qt::UserRole+1, "IsLauncher"}});
        auto *pin = new QStandardItem("Pin");
        pin->setData(true, Qt::UserRole+1);
        native.appendRow(pin);
        TaskRows rows(&manager);
        rows.setTaskModel(&native);
        const auto boundary = rows.roleNames().key("isSeparator");
        const auto labels = [&] {
            QStringList result;
            for (int i=0; i<rows.rowCount(); ++i) {
                result << (rows.index(i, 0).data(boundary).toBool() ? QStringLiteral("|") : rows.index(i, 0).data().toString());
            }
            return result.join(" ");
        };
        rows.setLayout({{"left", QStringList{id}}, {"center", QStringList{"#pinned", "#separator-1"}}, {"right", QStringList{other}}});
        manager.configure({id, other}, {});
        QTRY_COMPARE(labels(), "Counter (0) Pin | One Two");
        QCOMPARE(rows.visualRow(0), 1);
        QCOMPARE(rows.nativeRow(0), -1);
        QVERIFY(manager.activate(id, "counter"));
        QCOMPARE(labels(), "Counter (1) Pin | One Two");
        rows.setLayout({{"left", QStringList{}}, {"center", QStringList{other}}, {"right", QStringList{"#pinned", id}}});
        manager.configure({other, id}, {});
        QCOMPARE(labels(), "One Two Pin Counter (1)");
        native.removeRow(0);
        QCOMPARE(labels(), "One Two Counter (1)");
        manager.configure({}, {});
        QCOMPARE(rows.rowCount(), 0);
    }

    void targetedCandidateUpdates()
    {
        enum { Pinned = Qt::UserRole + 1, Activated, Active, AppId, Url };
        struct Model : QStandardItemModel {
            mutable QSet<int> inspected;
            QVariant data(const QModelIndex &index, int role) const override {
                if (role == Activated) inspected.insert(index.row());
                return QStandardItemModel::data(index, role);
            }
        } tasks;
        ModuleManager manager({});
        tasks.setItemRoleNames({{Pinned, "HasLauncher"}, {Activated, "LastActivated"}, {Active, "IsActive"},
                                {AppId, "AppId"}, {Url, "LauncherUrl"}});
        for (int i = 0; i < 60; ++i) {
            auto *item = new QStandardItem(QString::number(i));
            item->setData(i % 2 == 0, Pinned);
            tasks.appendRow(item);
        }
        tasks.item(1)->appendRow(new QStandardItem("Child"));
        TaskRows rows(&manager);
        rows.setTaskModel(&tasks);
        QTRY_COMPARE(manager.taskCandidates().size(), 30);
        const auto first = [&] { return manager.taskCandidates().first().toMap(); };
        const auto id = first().value("id");
        tasks.inspected.clear();
        bool remapped = false;
        const int native = rows.roleNames().key("nativeTaskRow");
        connect(&rows, &QAbstractItemModel::dataChanged, this,
            [&](const QModelIndex &, const QModelIndex &, const QList<int> &roles) {
                if (roles.contains(native)) remapped = true;
            });
        tasks.item(0)->setText("Pinned");
        tasks.item(1)->setText("New title");
        QTRY_COMPARE(first().value("title").toString(), "New title");
        QCOMPARE(tasks.inspected, QSet<int>{1});
        QCOMPARE(first().value("id"), id);
        QVERIFY(!remapped);

        {
            QSignalBlocker quiet(&tasks);
            tasks.item(1)->setData(QDateTime::fromMSecsSinceEpoch(20000), Activated);
        }
        tasks.item(1)->child(0)->setData(true, Active);
        QTRY_COMPARE(first().value("lastActivated").toLongLong(), 20000);

        // A new application identity can implicitly change launcher matching.
        {
            QSignalBlocker quiet(&tasks);
            tasks.item(0)->setData(false, Pinned);
        }
        tasks.item(0)->setData("editor", AppId);
        QTRY_COMPARE(manager.taskCandidates().size(), 31);
        QCOMPARE(first().value("title").toString(), "Pinned");
        {
            QSignalBlocker quiet(&tasks);
            tasks.item(0)->setData(true, Pinned);
        }
        tasks.item(0)->setData(QUrl("applications:editor.desktop"), Url);
        QTRY_COMPARE(manager.taskCandidates().size(), 30);
        QCOMPARE(first().value("id"), id);
        remapped = false;

        // Change membership and remove a dirty row before the queued refresh.
        tasks.item(59)->setText("Removed");
        tasks.removeRow(59);
        tasks.item(1)->setData(true, Pinned);
        QTRY_COMPARE(manager.taskCandidates().size(), 28);
        QCOMPARE(first().value("title").toString(), "3");
        QVERIFY(remapped);
    }

    void unpinnedTaskSection()
    {
        const QString module = "org.sarbalabs.unpinned";
        const QDir packageDir(QStringLiteral(UNPINNED_PACKAGE));
        ModuleCatalog catalog{{module, {{{"id", module}}, QUrl::fromLocalFile(packageDir.filePath("Main.qml"))}}};
        ModuleManager manager(catalog);
        QStandardItemModel source;
        enum { Pinned = Qt::UserRole + 1, Desktop, Activity, Activated, Active };
        source.setItemRoleNames({{Qt::DisplayRole, "display"}, {Pinned, "HasLauncher"},
            {Desktop, "VirtualDesktops"}, {Activity, "Activities"}, {Activated, "LastActivated"}, {Active, "IsActive"}});
        for (const auto &name : {"Zulu", "Pinned", "Alpha"}) source.appendRow(new QStandardItem(name));
        source.item(1)->setData(true, Pinned);
        source.item(0)->setData(QDateTime::fromMSecsSinceEpoch(10000), Activated);
        source.item(0)->setData(QVariantList{"second"}, Desktop);
        source.item(2)->setData(QVariantList{"first"}, Desktop);
        source.item(0)->setData(QStringList{"activity-b"}, Activity);
        source.item(2)->setData(QStringList{"activity-a"}, Activity);
        TaskRows rows(&manager);
        rows.setProperty("desktopIds", QVariantList{"second", "first"});
        rows.setProperty("activityNames", QVariantMap{{"activity-b", "Reading"}, {"activity-a", "Writing"}});
        rows.setTaskModel(&source);
        manager.configure({module}, {});
        QTRY_COMPARE(rows.rowCount(), 3);
        QVERIFY(rows.settingsForRow(-1).isEmpty());
        QVERIFY(rows.settingsForRow(0).isEmpty());
        QCOMPARE(rows.settingsForRow(1).value("id").toString(), module);
        QCOMPARE(rows.nativeRow(0), 1);
        QCOMPARE(rows.nativeRow(1), 2);
        for (const auto &sort : {"recent", "desktop", "activity", "name"}) {
            manager.configure({module}, {{module, QVariantMap{{"sort", sort}}}});
            QCOMPARE(rows.nativeRow(1), QByteArray(sort) == "name" ? 2 : 0);
            QCOMPARE(rows.visualRow(rows.nativeRow(2)), 2);
        }
        manager.configure({module}, {{module, QVariantMap{{"sort", "recent"}}}});
        QCOMPARE(rows.nativeRow(1), 0);
        {
            QSignalBlocker quiet(&source);
            source.item(2)->setData(QDateTime::fromMSecsSinceEpoch(20000), Activated);
        }
        source.item(2)->setData(true, Active);
        QTRY_COMPARE(rows.nativeRow(1), 2);
        source.item(0)->setData(true, Pinned);
        QTRY_COMPARE(manager.entries().size(), 1);
        QCOMPARE(rows.rowCount(), 3);
        QCOMPARE(rows.nativeRow(0), 0);
        manager.configure({}, {});
        QCOMPARE(rows.rowCount(), 2);
        source.item(1)->setData(false, Pinned);
        QTRY_COMPARE(rows.rowCount(), 1);
        manager.configure({module}, {});
        QTRY_COMPARE(rows.rowCount(), 3);
        source.removeRow(0);
        QTRY_COMPARE(rows.rowCount(), 2);
        QCOMPARE(rows.nativeRow(0), 1);
    }

    void separatorsFollowVisibleBlocks_data()
    {
        QTest::addColumn<QString>("zone");
        for (const auto key : {"left", "center", "right", "across-zones"}) QTest::newRow(key) << QString::fromLatin1(key);
    }

    void separatorsFollowVisibleBlocks()
    {
        QFETCH(QString, zone);
        const QString unpinned = "org.sarbalabs.unpinned";
        install("separator-fallback", id);
        auto catalog = discoverModules({dir.filePath("separator-fallback")});
        catalog.insert(unpinned, {{{"id", unpinned}}, QUrl::fromLocalFile(QStringLiteral(UNPINNED_PACKAGE) + "/Main.qml")});
        ModuleManager manager(catalog);
        QStandardItemModel tasks;
        tasks.setItemRoleNames({{Qt::DisplayRole, "display"}, {Qt::UserRole + 1, "IsLauncher"}});
        auto *pin = new QStandardItem("Pin");
        pin->setData(true, Qt::UserRole + 1);
        tasks.appendRow(pin);
        TaskRows rows(&manager);
        rows.setTaskModel(&tasks);
        const QStringList left{"#separator-first", "#pinned", "#separator-middle"};
        const QStringList center{"#separator-next", unpinned, "#separator-after"};
        const QStringList right{"#separator-more", id, "#separator-last"};
        if (zone == "across-zones") rows.setLayout({{"left", left}, {"center", center}, {"right", right}});
        else rows.setLayout({{zone, left + center + right}});
        const int block = rows.roleNames().key("dockBlock");
        const auto blocks = [&] {
            QStringList result;
            for (int i = 0; i < rows.rowCount(); ++i) result << rows.index(i, 0).data(block).toString();
            return result;
        };
        manager.configure({unpinned}, {});
        QTRY_COMPARE(blocks(), QStringList{"#pinned"});
        tasks.appendRow(new QStandardItem("Running"));
        QTRY_COMPARE(blocks(), (QStringList{"#pinned", "#separator-middle", unpinned}));
        manager.configure({unpinned, id}, {});
        const QStringList both{"#pinned", "#separator-middle", unpinned, "#separator-after", id};
        QTRY_COMPARE(blocks(), both);
        tasks.removeRow(1);
        QTRY_COMPARE(blocks(), (QStringList{"#pinned", "#separator-middle", id}));
        tasks.appendRow(new QStandardItem("Running again"));
        QTRY_COMPARE(blocks(), both);
        tasks.removeRows(0, 2);
        QTRY_COMPARE(blocks(), QStringList{id});
    }

    void migrateExistingModuleProfileOnce()
    {
        const auto path = dir.filePath("old-profile.ini");
        {
            QSettings old(path, QSettings::IniFormat);
            old.setValue("enabledModules", QStringList{id});
            old.setValue("taskSort", 3);
        }
        DockSettings upgraded(path);
        const QString module = "org.sarbalabs.unpinned";
        QCOMPARE(upgraded.values().value("enabledModules").toStringList(), QStringList({id, module}));
        QCOMPARE(upgraded.values().value("moduleSettings").toMap().value(module).toMap().value("sort"), "desktop");
        QVERIFY(upgraded.apply({{"enabledModules", QStringList{id}}}));
        QCOMPARE(DockSettings(path).values().value("enabledModules").toStringList(), QStringList{id});
    }

    void independentModuleLayouts()
    {
        const QString path = dir.filePath("zones.ini");
        const QString module = "org.sarbalabs.unpinned";
        const QVariantMap layout{{"left", QStringList{id}}, {"disabled", QStringList{"off"}},
                                 {"right", QStringList{module, "inner"}}};
        DockSettings first(path, true, nullptr, {}, "first");
        DockSettings second(path, true, nullptr, {}, "second");
        QVERIFY(first.apply({{"moduleZones", layout}}));
        QVERIFY(second.apply({{"moduleZones", QVariantMap{{"disabled", QStringList{module}}}}}));
        DockSettings restored(path, true, nullptr, {}, "first");
        const auto migrated = restored.values()["moduleZones"].toMap();
        QCOMPARE(migrated["center"].toStringList(), QStringList{"#pinned"});
        QCOMPARE(migrated["right"].toStringList(), QStringList({"inner", module, "off"}));
        QCOMPARE(migrated["disabled"].toStringList(), QStringList{"off"});
        QCOMPARE(restored.values()["enabledModules"].toStringList(), QStringList({id, "inner", module}));
        const QVariantMap custom{{"left", QStringList{"#pinned", "#separator-1"}},
                                 {"center", QStringList{module, "#separator-2", "off"}},
                                 {"right", QStringList{id, "inner"}}, {"disabled", QStringList{module}}};
        QVERIFY(restored.apply({{"moduleZones", custom}}));
        const auto reopened = DockSettings(path, true, nullptr, {}, "first").values();
        QCOMPARE(reopened["moduleZones"].toMap(), custom);
        QCOMPARE(reopened["enabledModules"].toStringList(), QStringList({"off", id, "inner"}));
        QVERIFY(DockSettings(path, true, nullptr, {}, "second").values()["enabledModules"].toStringList().isEmpty());
    }

    void folderShortcuts()
    {
        const QString module = "org.sarbalabs.folders";
        const QString root = dir.filePath("folder-test");
        const QString other = dir.filePath("alpha");
        QVERIFY(QDir().mkpath(root));
        QVERIFY(QDir().mkpath(other));
        const QString metadata = root + "/.directory";
        const QByteArray original("[Desktop Entry]\nIcon=folder-blue\n");
        write(metadata, original);
        const QString first = QUrl::fromLocalFile(root).toString();
        const QString second = QUrl::fromLocalFile(other).toString();
        DockSettings profile(dir.filePath("folder-profile.ini"));
        const QVariantList rows{QVariantMap{{"url", first}, {"icon", "folder-red"}}, QVariantMap{{"url", second}}};
        QVERIFY(profile.updateModuleSettings(module, {{"folders", rows}}));
        ModuleManager manager({{module, {{}, QUrl::fromLocalFile(QStringLiteral(FOLDERS_PACKAGE) + "/Main.qml")}}});
        auto refresh = [&] { manager.configure({module}, profile.values()["moduleSettings"].toMap()); };
        connect(&manager, &ModuleManager::preferencesEdited, &profile, &DockSettings::updateModuleSettings);
        connect(&profile, &DockSettings::changed, this, refresh);
        refresh();
        QVERIFY(manager.loaded(module));
        QCOMPARE(manager.entries().size(), 2);
        QCOMPARE(manager.entries().first().toMap()["icon"], "folder-red");
        QVERIFY(manager.trigger(module, first, "reset"));
        QCOMPARE(manager.entries().first().toMap()["icon"], "folder-blue");
        QFile saved(metadata);
        QVERIFY(saved.open(QIODevice::ReadOnly));
        QCOMPARE(saved.readAll(), original);
        saved.close();
        write(metadata, "[Desktop Entry]\nIcon=folder-green\n");
        QTRY_COMPARE(manager.entries().first().toMap()["icon"], "folder-green");
        QVERIFY(profile.updateModuleSettings(module, {{"sort", "name"}}));
        QCOMPARE(manager.entries().first().toMap()["id"], second);
        QVERIFY(!manager.moveEntry(module, first, second));
        QVERIFY(profile.updateModuleSettings(module, {{"sort", "manual"}}));
        QVERIFY(manager.moveEntry(module, first, second));
        QCOMPARE(manager.entries().first().toMap()["id"], second);
        DockSettings restored(dir.filePath("folder-profile.ini"));
        QCOMPARE(restored.values()["moduleSettings"].toMap()[module].toMap()["folders"].toList().first().toMap()["url"], second);
        QVERIFY(!manager.moveEntry(module, second, "missing"));
        QVERIFY(manager.moveEntry(module, first, second));
        QCOMPARE(manager.entries().first().toMap()["id"], first);
        QVERIFY(manager.trigger(module, first, "remove"));
        QCOMPARE(manager.entries().size(), 1);
        QVERIFY(QFileInfo::exists(metadata));
        QVERIFY(!manager.dropDocuments(module, first, {QUrl::fromLocalFile(metadata)}));
        QVERIFY(manager.trigger(module, second, "remove"));
        QVERIFY(manager.entries().isEmpty());
        QVERIFY(manager.acceptsDirectories());
        QVERIFY(manager.dropDirectories({QUrl(first), QUrl(second), QUrl(first)}));
        QCOMPARE(manager.entries().size(), 2);
        QCOMPARE(manager.entries().first().toMap()["id"], first);
        QVERIFY(manager.trigger(module, second, "remove"));
        QVERIFY(manager.insertDirectories(module, {}, {QUrl(second)}));
        QCOMPARE(manager.entries().last().toMap()["id"], second);
        QVERIFY(manager.trigger(module, second, "remove"));
        QVERIFY(!manager.insertDirectories(module, second, {QUrl(second)}));
        QVERIFY(manager.insertDirectories(module, first, {QUrl(second), QUrl(first), QUrl(second)}));
        QCOMPARE(manager.entries().size(), 2);
        QCOMPARE(manager.entries().first().toMap()["id"], second);
        QVERIFY(profile.updateModuleSettings(module, {{"sort", "name"}}));
        QVERIFY(!manager.insertDirectories(module, first, {QUrl(second)}));
        manager.configure({}, {});
        QVERIFY(!manager.acceptsDirectories());
        QVERIFY(!manager.dropDirectories({QUrl(first)}));
    }

    void profileRoundTrip()
    {
        const auto path = dir.filePath("profiles.ini");
        const QVariantMap options{{id, QVariantMap{{"label", "First"}}}};
        DockSettings first(path);
        QCOMPARE(first.values().value("enabledModules").toStringList(), QStringList{"org.sarbalabs.unpinned"});
        QVERIFY(first.apply({{"enabledModules", QStringList{id}}, {"moduleSettings", options}}));
        DockSettings restored(path), other(path, true, nullptr, {}, "docks/2");
        QCOMPARE(restored.values().value("enabledModules").toStringList(), QStringList{id});
        QCOMPARE(restored.values().value("moduleSettings").toMap(), options);
        QCOMPARE(other.values().value("enabledModules").toStringList(), QStringList{"org.sarbalabs.unpinned"});
    }
};
QTEST_GUILESS_MAIN(ModuleManagerTest)
#include "modulemanagertest.moc"
