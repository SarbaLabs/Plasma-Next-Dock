// SPDX-License-Identifier: GPL-2.0-or-later
#include <KFilePlacesModel>
#include <KIO/JobUiDelegateFactory>
#include <KIO/OpenUrlJob>
#include <Solid/DeviceNotifier>
#include <Solid/GenericInterface>
#include <Solid/OpticalDisc>
#include <Solid/OpticalDrive>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>
#include <Solid/StorageVolume>
#include <QDBusConnection>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QMessageBox>
#include <QQmlExtensionPlugin>
#include <qqml.h>
#include <QTimer>
#include <memory>
#include <utility>

namespace {
const QString service = QStringLiteral("org.freedesktop.UDisks2");
const QString driveInterface = service + QStringLiteral(".Drive");

// Hybrid images can expose the optical filesystem on a partition. UDisks
// owns the loop mapping on the parent block, not on that partition.
Solid::Device loopForBlock(const Solid::Device &block)
{
    const auto *properties = block.as<Solid::GenericInterface>();
    if (!properties) return Solid::Device();
    if (!properties->property(QStringLiteral("BackingFile")).toByteArray().isEmpty()) return block;
    const auto table = properties->property(QStringLiteral("Table")).value<QDBusObjectPath>().path();
    if (table.isEmpty() || table == QLatin1String("/")) return Solid::Device();
    Solid::Device parent(table);
    const auto *parentProperties = parent.as<Solid::GenericInterface>();
    if (parentProperties && !parentProperties->property(QStringLiteral("BackingFile")).toByteArray().isEmpty())
        return parent;
    return Solid::Device();
}

Solid::Device isoLoop(const Solid::Device &volume)
{
    const auto *filesystem = volume.as<Solid::StorageVolume>();
    if (!filesystem || !volume.is<Solid::StorageAccess>()) return Solid::Device();
    if (filesystem->fsType() != QLatin1String("iso9660") && filesystem->fsType() != QLatin1String("udf"))
        return Solid::Device();
    return loopForBlock(volume);
}

Solid::Device removableDrive(const Solid::Device &volume)
{
    if (!volume.is<Solid::OpticalDisc>()) {
        const auto *filesystem = volume.as<Solid::StorageVolume>();
        if (!filesystem || filesystem->isIgnored() || !volume.is<Solid::StorageAccess>()) return Solid::Device();
        if (filesystem->usage() != Solid::StorageVolume::FileSystem && filesystem->usage() != Solid::StorageVolume::Encrypted)
            return Solid::Device();
    }
    for (auto device = volume; device.isValid(); device = device.parent()) {
        if (const auto *drive = device.as<Solid::StorageDrive>()) {
            if (drive->driveType() == Solid::StorageDrive::CdromDrive || drive->isRemovable()
                || drive->bus() == Solid::StorageDrive::Usb) return device;
            // An ATA disk behind a USB bridge can retain its ATA bus in Solid.
            // Use the physical connection, without treating internal hotplug bays as external.
            const auto *properties = device.as<Solid::GenericInterface>();
            if (properties && properties->property(QStringLiteral("ConnectionBus")).toString() == QLatin1String("usb"))
                return device;
            const auto *block = volume.as<Solid::GenericInterface>();
            if (drive->isHotpluggable() && block) {
                const QVariant system = block->property(QStringLiteral("HintSystem"));
                if (system.isValid() && !system.toBool()) return device;
            }
            break;
        }
    }
    return Solid::Device();
}

void showError(const QString &message)
{
    auto *dialog = new QMessageBox(QMessageBox::Warning, QStringLiteral("Plasma Next Dock"), message, QMessageBox::Ok);
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->show();
}

void openVolume(const QUrl &url)
{
    if ((!url.isLocalFile() || url.toLocalFile().isEmpty()) && url.scheme() != QLatin1String("audiocd")) return;
    auto *job = new KIO::OpenUrlJob(url, QStringLiteral("inode/directory"));
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->start();
}

// One drive can expose several volumes. The request and capability watchers
// belong to this attachment, so removing it also cancels stale callbacks.
struct DriveState : QObject
{
    QString removal;
    bool removing = false;
    QPersistentModelIndex detachAfterUnmount;
};

class UsbStorage : public QObject
{
    Q_OBJECT
public:
    UsbStorage()
    {
        refreshTimer.setSingleShot(true);
        connect(&refreshTimer, &QTimer::timeout, this, &UsbStorage::refresh);
        const auto schedule = [this] { refreshTimer.start(0); };
        // Blank and other non-mountable discs need not have a KDE Places row.
        for (const auto &disc : Solid::Device::listFromType(Solid::DeviceInterface::OpticalDisc))
            discs.insert(disc.udi());
        connect(Solid::DeviceNotifier::instance(), &Solid::DeviceNotifier::deviceAdded, this, [this](const QString &udi) {
            if (Solid::Device(udi).is<Solid::OpticalDisc>()) { discs.insert(udi); refreshTimer.start(0); }
        });
        connect(Solid::DeviceNotifier::instance(), &Solid::DeviceNotifier::deviceRemoved, this, [this](const QString &udi) {
            if (discs.remove(udi)) refreshTimer.start(0);
        });
        connect(&places, &KFilePlacesModel::rowsInserted, this, schedule);
        connect(&places, &KFilePlacesModel::rowsRemoved, this, schedule);
        connect(&places, &KFilePlacesModel::modelReset, this, schedule);
        connect(&places, &KFilePlacesModel::layoutChanged, this, schedule);
        connect(&places, &KFilePlacesModel::dataChanged, this, schedule);
        connect(&places, &KFilePlacesModel::errorMessage, this, &showError);
        connect(&places, &KFilePlacesModel::setupDone, this, [this](const QModelIndex &idx, bool success) {
            if (openAfterMount.removeAll(idx) && success) openVolume(places.url(idx));
            refresh();
        });
        connect(&places, &KFilePlacesModel::teardownDone, this, [this](const QModelIndex &idx, Solid::ErrorType error) {
            if (!idx.isValid()) return;
            const auto volume = places.deviceForIndex(idx);
            const auto loop = isoLoop(volume);
            auto *state = drives.value(loop.udi());
            if (!state || state->detachAfterUnmount != idx) return;
            state->detachAfterUnmount = QPersistentModelIndex();
            state->removing = false;
            if (error == Solid::NoError && !volume.as<Solid::StorageAccess>()->isAccessible()
                && !otherMountedVolume(loop, volume.udi()))
                removeDevice(loop, state);
            refresh();
        });
        refresh();
    }

    QVariantList volumes;
    void run(const QString &id, const QString &action)
    {
        // Re-resolve both state and permissions when a menu outlives its volume.
        refresh();
        const auto idx = indexes.value(id);
        if (!idx.isValid() && !discs.contains(id)) return;
        const auto volume = idx.isValid() ? places.deviceForIndex(idx) : Solid::Device(id);
        const auto loop = isoLoop(volume);
        const auto drive = loop.isValid() ? loop : removableDrive(volume);
        auto *state = drives.value(drive.udi());
        if (!state || state->removing) return;
        const bool mountable = idx.isValid() && volume.is<Solid::StorageAccess>();
        const auto access = places.deviceAccessibility(idx);
        if (action == "remove" && loop.isValid()) {
            if (otherMountedVolume(loop, id)) return;
            if (access == KFilePlacesModel::Accessible && places.isTeardownAllowed(idx)) {
                state->detachAfterUnmount = idx;
                state->removing = true;
                places.requestTeardown(idx);
            } else if (access == KFilePlacesModel::SetupNeeded) {
                removeDevice(loop, state);
            }
        } else if (action == "remove" && idx.isValid() && volume.parent().is<Solid::OpticalDrive>()) {
            // KDE handles unmount-before-eject and reports busy or denied requests.
            if (access == KFilePlacesModel::Accessible || access == KFilePlacesModel::SetupNeeded)
                places.requestEject(idx);
        } else if (!mountable && action == "open" && idx.isValid()) {
            openVolume(places.url(idx));
        } else if (mountable && access == KFilePlacesModel::SetupNeeded && (action == "mount" || action == "open")) {
            if (action == "open") openAfterMount.append(idx);
            places.requestSetup(idx);
        } else if (access == KFilePlacesModel::Accessible && action == "open") {
            openVolume(places.url(idx));
        } else if (access == KFilePlacesModel::Accessible && action == "unmount" && places.isTeardownAllowed(idx)) {
            places.requestTeardown(idx);
        } else if (action == "remove" && !state->removal.isEmpty() && !inUse.contains(drive.udi())) {
            removeDevice(drive, state);
        }
        refresh();
    }
Q_SIGNALS:
    void changed();
private:
    bool otherMountedVolume(const Solid::Device &loop, const QString &id) const
    {
        for (int i = 0; i < places.rowCount(); ++i) {
            const auto sibling = places.deviceForIndex(places.index(i, 0));
            const auto *access = sibling.as<Solid::StorageAccess>();
            if (sibling.udi() != id && access && access->isAccessible() && loopForBlock(sibling).udi() == loop.udi())
                return true;
        }
        return false;
    }

    void removeDevice(const Solid::Device &drive, DriveState *state)
    {
        state->removing = true;
        const auto interface = state->removal == QLatin1String("Delete") ? service + QStringLiteral(".Loop") : driveInterface;
        auto msg = QDBusMessage::createMethodCall(service, drive.udi(), interface, state->removal);
        msg << QVariantMap();
        msg.setInteractiveAuthorizationAllowed(true);
        auto *watch = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), state);
        connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch, state] {
            QDBusPendingReply<> reply = *watch;
            state->removing = false;
            watch->deleteLater();
            if (reply.isError()) showError(reply.error().message().toHtmlEscaped());
            refresh();
        });
    }

    DriveState *observeDrive(const QString &udi, bool optical, bool loop)
    {
        if (auto *existing = drives.value(udi)) return existing;
        auto *state = new DriveState;
        state->setParent(this);
        drives.insert(udi, state);
        if (loop) {
            state->removal = QStringLiteral("Delete");
            return state;
        }
        // Solid handles mounting through Places. UDisks additionally advertises
        // whether this physical drive supports power-off or media ejection.
        if (!udi.startsWith("/org/freedesktop/UDisks2/drives/")) return state;
        auto msg = QDBusMessage::createMethodCall(service, udi, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
        msg << driveInterface;
        auto *watch = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), state);
        connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch, state, optical] {
            QDBusPendingReply<QVariantMap> reply = *watch;
            watch->deleteLater();
            if (reply.isError()) return;
            const auto props = reply.value();
            // UDisks checks the drive and its siblings for users before power-off.
            if (!optical && props.value("CanPowerOff").toBool())
                state->removal = QStringLiteral("PowerOff");
            else if (props.value("Ejectable").toBool())
                state->removal = QStringLiteral("Eject");
            refresh();
        });
        return state;
    }

    void refresh()
    {
        indexes.clear();
        inUse.clear();
        QSet<QString> present;
        QVariantList rows;
        const auto append = [&](const Solid::Device &volume, const QModelIndex &idx) {
            const auto loop = isoLoop(volume);
            const auto drive = loop.isValid() ? loop : removableDrive(volume);
            if (!drive.isValid()) return;
            indexes.insert(volume.udi(), idx);
            present.insert(drive.udi());
            const bool optical = loop.isValid() || drive.as<Solid::StorageDrive>()->driveType() == Solid::StorageDrive::CdromDrive || volume.is<Solid::OpticalDisc>();
            const bool mountable = idx.isValid() && volume.is<Solid::StorageAccess>();
            auto *state = observeDrive(drive.udi(), optical, loop.isValid());
            const auto access = places.deviceAccessibility(idx);
            const bool mounted = mountable && access == KFilePlacesModel::Accessible;
            if ((mountable && access != KFilePlacesModel::SetupNeeded) || (!loop.isValid() && drive.as<Solid::StorageDrive>()->isInUse()))
                inUse.insert(drive.udi());
            QString icon = idx.isValid() ? idx.data(KFilePlacesModel::IconNameRole).toString() : volume.icon();
            if (optical && !icon.startsWith(QLatin1String("media-optical"))) icon = QStringLiteral("media-optical");
            if (icon.isEmpty()) icon = QStringLiteral("drive-removable-media");
            QString name = idx.data(Qt::DisplayRole).toString();
            if (name.isEmpty()) name = volume.description();
            if (name.isEmpty()) name = volume.udi().section('/', -1);
            rows.append(QVariantMap{{"id", volume.udi()}, {"drive", drive.udi()}, {"icon", icon}, {"name", name},
                                    {"mountable", mountable}, {"canOpen", mountable || (idx.isValid() && places.url(idx).scheme() == QLatin1String("audiocd"))},
                                    {"mounted", mounted}, {"canUnmount", mounted && places.isTeardownAllowed(idx)},
                                    {"busy", state->removing || (mountable && !mounted && access != KFilePlacesModel::SetupNeeded)},
                                    {"detachAllowed", loop.isValid() && !otherMountedVolume(loop, volume.udi()) && (!mounted || places.isTeardownAllowed(idx))},
                                    {"nativeEject", idx.isValid() && volume.parent().is<Solid::OpticalDrive>()},
                                    {"removal", state->removal}});
        };
        for (int i = 0; i < places.rowCount(); ++i) {
            const auto idx = places.index(i, 0);
            const auto device = places.deviceForIndex(idx);
            if (device.isValid()) append(device, idx);
        }
        for (const auto &udi : std::as_const(discs))
            if (!indexes.contains(udi)) append(Solid::Device(udi), {});
        for (auto it = drives.begin(); it != drives.end();) {
            if (present.contains(it.key())) { ++it; continue; }
            delete it.value();
            it = drives.erase(it);
        }
        openAfterMount.removeAll(QPersistentModelIndex());
        for (auto &row : rows) {
            auto data = row.toMap();
            const bool driveAvailable = !inUse.contains(data.take("drive").toString());
            const bool nativeEject = data.take("nativeEject").toBool();
            if (nativeEject) data.insert("removal", QStringLiteral("Eject"));
            const bool detachAllowed = data.take("detachAllowed").toBool();
            data.insert("canRemove", data["removal"] == QLatin1String("Delete") ? detachAllowed : nativeEject || driveAvailable);
            row = data;
        }
        if (rows == volumes) return;
        volumes = rows;
        Q_EMIT changed();
    }

    KFilePlacesModel places;
    QTimer refreshTimer;
    QHash<QString, QPersistentModelIndex> indexes;
    QList<QPersistentModelIndex> openAfterMount;
    QHash<QString, DriveState *> drives;
    QSet<QString> inUse;
    QSet<QString> discs;
};
}

// Share pending operations between docks; release the observer when the last
// USB module goes away, while keeping each QML engine's object ownership local.
class UsbTools : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList volumes READ volumes NOTIFY changed)
public:
    UsbTools()
    {
        static std::weak_ptr<UsbStorage> shared;
        storage = shared.lock();
        if (!storage) shared = storage = std::make_shared<UsbStorage>();
        connect(storage.get(), &UsbStorage::changed, this, &UsbTools::changed);
    }
    QVariantList volumes() const { return storage->volumes; }
    Q_INVOKABLE void run(const QString &id, const QString &action) { storage->run(id, action); }
Q_SIGNALS:
    void changed();
private:
    std::shared_ptr<UsbStorage> storage;
};

class UsbPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override { qmlRegisterType<UsbTools>(uri, 1, 0, "UsbTools"); }
};
#include "usbtools.moc"
