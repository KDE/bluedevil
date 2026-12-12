/*
 *   SPDX-FileCopyrightText: 2026 Andelib Taref Ababa
 *
 *   SPDX-License-Identifier: GPL-2.0-or-later
 */

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QTest>
#include <QTimer>

#include <KConfigGroup>
#include <KDEDModule>
#include <KPluginFactory>
#include <KSharedConfig>

#include <BluezQt/Manager>

#include <memory>

using namespace Qt::StringLiterals;

using Interfaces = QMap<QString, QVariantMap>;
using ManagedObjects = QMap<QDBusObjectPath, Interfaces>;
Q_DECLARE_METATYPE(Interfaces)
Q_DECLARE_METATYPE(ManagedObjects)

static const QString s_adapterPath = u"/org/bluez/hci0"_s;
static const QString s_devicePath = u"/org/bluez/hci0/dev_40_79_6A_0C_39_75"_s;
static const QString s_deviceAddress = u"40:79:6A:0C:39:75"_s;
static const QString s_adapterInterface = u"org.bluez.Adapter1"_s;
static const QString s_deviceInterface = u"org.bluez.Device1"_s;

// Plays the role of bluetoothd with one adapter and one paired device, obexd, and logind
class FakeSystem : public QDBusVirtualObject
{
    Q_OBJECT

public:
    explicit FakeSystem(const QDBusConnection &connection)
        : m_connection(connection)
    {
    }

    bool start()
    {
        return m_connection.registerVirtualObject(u"/"_s, this, QDBusConnection::SubPath) && m_connection.registerService(u"org.bluez"_s)
            && m_connection.registerService(u"org.bluez.obex"_s) && m_connection.registerService(u"org.freedesktop.login1"_s);
    }

    void prepareForSleep(bool active)
    {
        sendLogindSignal(u"PrepareForSleep"_s, active);
    }

    void prepareForShutdown(bool active)
    {
        sendLogindSignal(u"PrepareForShutdown"_s, active);
    }

    void removeAdapter()
    {
        present = false;
        powered = false;
        deviceConnected = false;
        sendInterfacesRemoved(s_devicePath, s_deviceInterface);
        sendInterfacesRemoved(s_adapterPath, s_adapterInterface);
    }

    void addAdapter(bool isPowered)
    {
        present = true;
        powered = isPowered;
        sendInterfacesAdded(s_adapterPath, {{s_adapterInterface, adapterProperties()}});
        sendInterfacesAdded(s_devicePath, {{s_deviceInterface, deviceProperties()}});
    }

    void setDeviceConnected(bool connected)
    {
        deviceConnected = connected;
        sendPropertyChanged(s_devicePath, s_deviceInterface, u"Connected"_s, connected);
    }

    QString introspect(const QString &) const override
    {
        return {};
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.member() == "GetManagedObjects"_L1) {
            connection.send(message.createReply(QVariant::fromValue(managedObjects())));
        } else if (message.member() == "Set"_L1 && message.arguments().at(1) == u"Powered"_s) {
            const bool on = message.arguments().at(2).value<QDBusVariant>().variant().toBool();
            // Powering an adapter takes a moment, and bluetoothd only replies once it's done
            QTimer::singleShot(200, this, [this, message, connection, on] {
                powered = on;
                ++powerRequests;
                sendPropertyChanged(s_adapterPath, s_adapterInterface, u"Powered"_s, on);
                connection.send(message.createReply());
            });
        } else if (message.member() == "Connect"_L1) {
            ++connectRequests;
            if (!powered || !deviceReachable) {
                connection.send(message.createErrorReply(u"org.bluez.Error.NotReady"_s, u"Resource Not Ready"_s));
            } else {
                setDeviceConnected(true);
                connection.send(message.createReply());
            }
        } else if (message.path() == "/org/bluez"_L1 || message.path() == "/org/bluez/obex"_L1) {
            // Agent registration
            connection.send(message.createReply());
        } else {
            return false;
        }
        return true;
    }

    bool present = true;
    bool powered = true;
    bool deviceConnected = true;
    bool deviceReachable = true;
    int powerRequests = 0;
    int connectRequests = 0;

private:
    QVariantMap adapterProperties() const
    {
        return {{u"Address"_s, u"1C:E5:C3:BC:94:7E"_s}, {u"Name"_s, u"TestAdapter"_s}, {u"Alias"_s, u"TestAdapter"_s}, {u"Powered"_s, powered}};
    }

    QVariantMap deviceProperties() const
    {
        return {{u"Address"_s, s_deviceAddress},
                {u"Name"_s, u"TestHeadphones"_s},
                {u"Alias"_s, u"TestHeadphones"_s},
                {u"Paired"_s, true},
                {u"Connected"_s, deviceConnected},
                {u"Adapter"_s, QVariant::fromValue(QDBusObjectPath(s_adapterPath))}};
    }

    ManagedObjects managedObjects() const
    {
        ManagedObjects objects;
        objects[QDBusObjectPath(u"/org/bluez"_s)] = {{u"org.bluez.AgentManager1"_s, {}}, {u"org.bluez.ProfileManager1"_s, {}}};
        objects[QDBusObjectPath(u"/org/bluez/obex"_s)] = {{u"org.bluez.obex.AgentManager1"_s, {}}, {u"org.bluez.obex.Client1"_s, {}}};
        if (present) {
            objects[QDBusObjectPath(s_adapterPath)] = {{s_adapterInterface, adapterProperties()}};
            objects[QDBusObjectPath(s_devicePath)] = {{s_deviceInterface, deviceProperties()}};
        }
        return objects;
    }

    void sendLogindSignal(const QString &name, bool active)
    {
        QDBusMessage signal = QDBusMessage::createSignal(u"/org/freedesktop/login1"_s, u"org.freedesktop.login1.Manager"_s, name);
        signal << active;
        m_connection.send(signal);
    }

    void sendInterfacesAdded(const QString &path, const Interfaces &interfaces)
    {
        QDBusMessage signal = QDBusMessage::createSignal(u"/"_s, u"org.freedesktop.DBus.ObjectManager"_s, u"InterfacesAdded"_s);
        signal << QVariant::fromValue(QDBusObjectPath(path)) << QVariant::fromValue(interfaces);
        m_connection.send(signal);
    }

    void sendInterfacesRemoved(const QString &path, const QString &interface)
    {
        QDBusMessage signal = QDBusMessage::createSignal(u"/"_s, u"org.freedesktop.DBus.ObjectManager"_s, u"InterfacesRemoved"_s);
        signal << QVariant::fromValue(QDBusObjectPath(path)) << QStringList{interface};
        m_connection.send(signal);
    }

    void sendPropertyChanged(const QString &path, const QString &interface, const QString &name, const QVariant &value)
    {
        QDBusMessage signal = QDBusMessage::createSignal(path, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s);
        signal << interface << QVariantMap{{name, value}} << QStringList();
        m_connection.send(signal);
    }

    QDBusConnection m_connection;
};

class DeviceMonitorTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase();
    void init();
    void cleanup();
    void cleanupTestCase();

    void doesNotReconnectWhenAdapterIsReplugged();
    void reconnectsWhenAdapterStays();
    void reconnectsWhenAdapterReturnsAfterResume_data();
    void reconnectsWhenAdapterReturnsAfterResume();
    void reconnectsWhenAdapterIsResetJustAfterResume();
    void leavesDeviceDisconnectedBeforeSleepAlone();
    void reconnectsAfterReboot();
    void savesOnExitAfterCancelledShutdown();

private:
    void startDaemon();
    void restart();

    QProcess m_bus;
    QString m_busAddress;
    std::unique_ptr<FakeSystem> m_system;
    std::unique_ptr<KDEDModule> m_daemon;
};

void DeviceMonitorTest::initTestCase()
{
    QStandardPaths::setTestModeEnabled(true);

    qDBusRegisterMetaType<Interfaces>();
    qDBusRegisterMetaType<ManagedObjects>();

    // The daemon restores the rfkill state on startup. Start out with the current
    // one, so that running this test doesn't switch the real Bluetooth on or off.
    auto config = KSharedConfig::openConfig(u"bluedevilglobalrc"_s);
    const QStringList groups = config->groupList();
    for (const QString &group : groups) {
        config->deleteGroup(group);
    }
    config->group(u"General"_s).writeEntry("bluetoothBlocked", BluezQt::Manager().isBluetoothBlocked());
    config->group(u"Devices"_s).writeEntry("connectedDevices", QStringList{s_deviceAddress});
    QVERIFY(config->sync());

    // A bus of our own, which doesn't start any services
    QTemporaryFile busConfig;
    QVERIFY(busConfig.open());
    busConfig.write(R"(<busconfig>
  <listen>unix:tmpdir=/tmp</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>)");
    busConfig.close();

    m_bus.start(u"dbus-daemon"_s, {u"--nofork"_s, u"--print-address"_s, u"--config-file=%1"_s.arg(busConfig.fileName())});
    QVERIFY2(m_bus.waitForReadyRead(), qPrintable(m_bus.errorString()));
    m_busAddress = QString::fromLocal8Bit(m_bus.readLine()).trimmed();
    QVERIFY(!m_busAddress.isEmpty());
    qputenv("DBUS_SESSION_BUS_ADDRESS", m_busAddress.toLocal8Bit());
    qputenv("DBUS_SYSTEM_BUS_ADDRESS", m_busAddress.toLocal8Bit());
}

void DeviceMonitorTest::init()
{
    m_system = std::make_unique<FakeSystem>(QDBusConnection::connectToBus(m_busAddress, u"fakesystem"_s));
    QVERIFY(m_system->start());

    startDaemon();
    QVERIFY(m_system->powerRequests > 0);
    QVERIFY(m_system->deviceConnected);
    m_system->powerRequests = 0;
    m_system->connectRequests = 0;
}

void DeviceMonitorTest::startDaemon()
{
    const auto factory = KPluginFactory::loadFactory(KPluginMetaData(QStringLiteral(KDED_PLUGIN_PATH)));
    QVERIFY2(factory, qPrintable(factory.errorString));
    m_daemon.reset(factory.plugin->create<KDEDModule>());
    QVERIFY(m_daemon);

    // The daemon restores the adapter's state one second after finding it. Let that
    // finish, so that it doesn't get mixed up with what the tests do.
    QTest::qWait(1500);
}

// Ends the session and starts a new one, with the device disconnected
void DeviceMonitorTest::restart()
{
    cleanup();
    m_system = std::make_unique<FakeSystem>(QDBusConnection::connectToBus(m_busAddress, u"fakesystem"_s));
    m_system->deviceConnected = false;
    QVERIFY(m_system->start());
    startDaemon();
}

void DeviceMonitorTest::cleanup()
{
    m_daemon.reset();
    m_system.reset();
    QDBusConnection::disconnectFromBus(u"fakesystem"_s);
}

void DeviceMonitorTest::cleanupTestCase()
{
    m_bus.terminate();
    m_bus.waitForFinished();
}

void DeviceMonitorTest::doesNotReconnectWhenAdapterIsReplugged()
{
    m_system->removeAdapter();
    QTest::qWait(100);
    m_system->addAdapter(true);

    QTRY_COMPARE(m_system->powerRequests, 1);
    QTest::qWait(300);
    QCOMPARE(m_system->connectRequests, 0);
}

void DeviceMonitorTest::reconnectsWhenAdapterStays()
{
    m_system->prepareForSleep(true);
    QTest::qWait(100);
    m_system->setDeviceConnected(false);
    m_system->prepareForSleep(false);

    QTRY_VERIFY(m_system->deviceConnected);
}

void DeviceMonitorTest::reconnectsWhenAdapterReturnsAfterResume_data()
{
    QTest::addColumn<bool>("powered");

    QTest::newRow("adapter comes back powered") << true;
    QTest::newRow("adapter comes back unpowered") << false;
}

void DeviceMonitorTest::reconnectsWhenAdapterReturnsAfterResume()
{
    QFETCH(bool, powered);

    m_system->prepareForSleep(true);
    QTest::qWait(100);
    m_system->removeAdapter();
    m_system->prepareForSleep(false);
    QTest::qWait(100);
    QCOMPARE(m_system->connectRequests, 0);
    m_system->addAdapter(powered);

    QTRY_VERIFY(m_system->deviceConnected);
}

void DeviceMonitorTest::reconnectsWhenAdapterIsResetJustAfterResume()
{
    m_system->prepareForSleep(true);
    QTest::qWait(100);
    m_system->setDeviceConnected(false);
    m_system->deviceReachable = false;
    m_system->prepareForSleep(false);
    QTRY_COMPARE(m_system->connectRequests, 1);
    QVERIFY(!m_system->deviceConnected);

    m_system->removeAdapter();
    QTest::qWait(100);
    m_system->deviceReachable = true;
    m_system->addAdapter(true);

    QTRY_VERIFY(m_system->deviceConnected);
}

void DeviceMonitorTest::leavesDeviceDisconnectedBeforeSleepAlone()
{
    m_system->setDeviceConnected(false);
    QTest::qWait(100);
    m_system->prepareForSleep(true);
    QTest::qWait(100);
    m_system->removeAdapter();
    m_system->prepareForSleep(false);
    QTest::qWait(100);
    m_system->addAdapter(true);

    // The adapter has been restored, so the devices would be next
    QTRY_COMPARE(m_system->powerRequests, 1);
    QTest::qWait(300);
    QCOMPARE(m_system->connectRequests, 0);
    m_system->setDeviceConnected(true);
}

void DeviceMonitorTest::reconnectsAfterReboot()
{
    // bluetoothd may be stopped before the session is, which removes everything
    m_system->prepareForShutdown(true);
    m_system->removeAdapter();
    QTest::qWait(100);

    restart();

    QVERIFY(m_system->deviceConnected);
}

void DeviceMonitorTest::savesOnExitAfterCancelledShutdown()
{
    m_system->prepareForShutdown(true);
    m_system->prepareForShutdown(false);
    m_system->setDeviceConnected(false);
    QTest::qWait(100);

    restart();

    QCOMPARE(m_system->connectRequests, 0);
    m_system->setDeviceConnected(true);
    QTest::qWait(100);
}

QTEST_GUILESS_MAIN(DeviceMonitorTest)

#include "devicemonitortest.moc"
