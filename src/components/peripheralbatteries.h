/*
    SPDX-FileCopyrightText: 2026 Sean Seymour <sean@seanjseymour.com>

    SPDX-License-Identifier: LGPL-2.1-only OR LGPL-3.0-only OR LicenseRef-KDE-Accepted-LGPL
*/

#pragma once

#include <QHash>
#include <QVariantMap>
#include <Solid/Device>
#include <qqmlregistration.h>

class PeripheralBatteries : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap percentages READ percentages NOTIFY percentagesChanged)

public:
    explicit PeripheralBatteries(QObject *parent = nullptr);

    QVariantMap percentages() const;

Q_SIGNALS:
    void percentagesChanged();

private:
    void addDevice(const Solid::Device &device);

    struct Entry {
        Solid::Device device;
        QString address;
    };
    QHash<QString /*udi*/, Entry> m_devices;
};
