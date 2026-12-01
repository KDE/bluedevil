/*
    SPDX-FileCopyrightText: 2026 Sean Seymour <sean@seanjseymour.com>

    SPDX-License-Identifier: LGPL-2.1-only OR LGPL-3.0-only OR LicenseRef-KDE-Accepted-LGPL
*/

#include "peripheralbatteries.h"

#include <QRegularExpression>
#include <Solid/Battery>
#include <Solid/DeviceNotifier>

PeripheralBatteries::PeripheralBatteries(QObject *parent)
    : QObject(parent)
{
    auto *notifier = Solid::DeviceNotifier::instance();
    connect(notifier, &Solid::DeviceNotifier::deviceAdded, this, [this](const QString &udi) {
        addDevice(Solid::Device(udi));
    });
    connect(notifier, &Solid::DeviceNotifier::deviceRemoved, this, [this](const QString &udi) {
        if (m_devices.remove(udi)) {
            Q_EMIT percentagesChanged();
        }
    });
    const auto batteries = Solid::Device::listFromType(Solid::DeviceInterface::Battery);
    for (const auto &device : batteries) {
        addDevice(device);
    }
}

void PeripheralBatteries::addDevice(const Solid::Device &device)
{
    auto *battery = device.as<Solid::Battery>();
    if (!battery || battery->isPowerSupply() || m_devices.contains(device.udi())) {
        return;
    }

    static const QRegularExpression addressPattern(QStringLiteral("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$"));
    // UPower reports the Bluetooth address as the serial for HID peripherals.
    const QString address = battery->serial();
    if (!addressPattern.match(address).hasMatch()) {
        return;
    }

    m_devices.insert(device.udi(), {device, address.toUpper()});
    connect(battery, &Solid::Battery::chargePercentChanged, this, &PeripheralBatteries::percentagesChanged);
    connect(battery, &Solid::Battery::presentStateChanged, this, &PeripheralBatteries::percentagesChanged);
    Q_EMIT percentagesChanged();
}

QVariantMap PeripheralBatteries::percentages() const
{
    QVariantMap percentages;
    for (const auto &entry : m_devices) {
        const auto *battery = entry.device.as<Solid::Battery>();
        if (battery && battery->isPresent()) {
            const int percent = battery->chargePercent();
            if (percent >= 0 && percent <= 100) {
                percentages.insert(entry.address, percent);
            }
        }
    }
    return percentages;
}

#include "moc_peripheralbatteries.cpp"
