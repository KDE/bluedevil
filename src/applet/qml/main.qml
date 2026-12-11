/*
    SPDX-FileCopyrightText: 2013-2014 Jan Grulich <jgrulich@redhat.com>
    SPDX-FileCopyrightText: 2014-2015 David Rosca <nowrep@gmail.com>
    SPDX-FileCopyrightText: 2024 ivan tkachenko <me@ratijas.tk>

    SPDX-License-Identifier: LGPL-2.1-only OR LGPL-3.0-only OR LicenseRef-KDE-Accepted-LGPL
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.bluezqt as BluezQt
import org.kde.bluedevil.components as BluedevilComponents
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.private.bluetooth as PlasmaBt

PlasmoidItem {
    id: root

    readonly property alias addDeviceAction: addDeviceAction
    readonly property alias toggleBluetoothAction: toggleBluetoothAction
    readonly property alias toggleBadgeAction: toggleBadgeAction
    readonly property alias toggleBlockedAction: toggleBlockedAction
    readonly property alias configureAction: configureAction

    switchWidth: Kirigami.Units.gridUnit * 15
    switchHeight: Kirigami.Units.gridUnit * 14

    fullRepresentation: FullRepresentation {
        plasmoidItem: root
        addDeviceAction: root.addDeviceAction
        toggleBluetoothAction: root.toggleBluetoothAction
        toggleBadgeAction: root.toggleBadgeAction
        toggleBlockedAction: root.toggleBlockedAction
        configureAction: root.configureAction
        onSetBluetoothEnabledRequested: enable => root.setBluetoothEnabled(enable)
    }

    Plasmoid.status: BluezQt.Manager.bluetoothOperational ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    Plasmoid.busy: PlasmaBt.SharedDevicesStateProxyModel.connecting || PlasmaBt.SharedDevicesStateProxyModel.disconnecting

    Plasmoid.icon: {
        if (BluezQt.Manager.connectedDevices.length > 0) {
            return "network-bluetooth-activated-symbolic";
        }
        if (!BluezQt.Manager.bluetoothOperational) {
            return "network-bluetooth-inactive-symbolic";
        }
        return "network-bluetooth-symbolic";
    }
    toolTipMainText: i18nc("@info:tooltip widget tooltip main", "Bluetooth")
    toolTipSubText: {
        const connectedDevices = BluezQt.Manager.connectedDevices;
        if (BluezQt.Manager.bluetoothBlocked) {
            return i18nc("@info:tooltip widget tooltip sub", "Bluetooth is disabled; middle-click to enable");
        }
        if (!BluezQt.Manager.bluetoothOperational) {
            if (BluezQt.Manager.adapters.length === 0) {
                return i18nc("@info:tooltip widget tooltip sub", "No adapters available");
            }
            return i18nc("@info:tooltip widget tooltip sub", "Bluetooth is offline");
        }

        const hint = i18nc("@info:tooltip widget tooltip sub", "Middle-click to disable Bluetooth");

        if (connectedDevices.length === 0) {
            return "%1\n%2".arg(i18nc("@info:tooltip widget tooltip sub", "No connected devices")).arg(hint);

        } else if (connectedDevices.length === 1) {
            const device = connectedDevices[0];
            const name = i18nc("@info:tooltip widget tooltip sub %1 is device name", "%1 connected", device.name);
            const batteryText = BluedevilComponents.BatteryUtils.batteryLabels(device).join(" · ");
            let text = batteryText !== "" ? "%1 · %2".arg(name).arg(batteryText) : name;
            return "%1\n%2".arg(text).arg(hint);

        } else {
            let text = i18ncp("Number of connected devices", "%1 connected device", "%1 connected devices", connectedDevices.length);
            connectedDevices.forEach(device => {
                const batteryText = BluedevilComponents.BatteryUtils.batteryLabels(device).join(" · ");
                text += batteryText !== ""
                    ? "\n \u2022 %1 · %2".arg(device.name).arg(batteryText)
                    : "\n \u2022 %1".arg(device.name);
            })
            text += "\n%1".arg(hint);
            return text;
        }
    }

    badgeText: Plasmoid.configuration.showNumberOfConnectedDevices && BluezQt.Manager.connectedDevices.length > 0
        ? BluezQt.Manager.connectedDevices.length
        : ""

    Plasmoid.onSecondaryActivated: {
        toggleBluetoothAction.trigger();
    }

    function setBluetoothEnabled(enable: bool): void {
        BluezQt.Manager.bluetoothBlocked = !enable;

        BluezQt.Manager.adapters.forEach(adapter => {
            adapter.powered = enable;
        });
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            id: toggleBluetoothAction
            text: i18nc("@option:check", "Enable Bluetooth")
            icon.name: "preferences-system-bluetooth-symbolic"
            priority: PlasmaCore.Action.LowPriority
            checkable: true
            checked: BluezQt.Manager.bluetoothOperational
            visible: BluezQt.Manager.bluetoothBlocked || BluezQt.Manager.adapters.length > 0
            onTriggered: root.setBluetoothEnabled(checked);
        },
        PlasmaCore.Action {
            id: addDeviceAction
            text: i18nc("@action:button", "Pair Device…")
            icon.name: "list-add-symbolic"
            priority: PlasmaCore.Action.HighPriority
            visible: !BluezQt.Manager.bluetoothBlocked
            onTriggered: PlasmaBt.LaunchApp.launchWizard()
        },
        PlasmaCore.Action {
            id: toggleBadgeAction
            text: i18nc("@item:inmenu", "Show badge with number of connected devices")
            icon.name: "draw-number-symbolic"
            alwaysShowAsMenu: true
            checkable: true
            checked: Plasmoid.configuration.showNumberOfConnectedDevices
            onTriggered: Plasmoid.configuration.showNumberOfConnectedDevices = checked
        },
        PlasmaCore.Action {
            id: toggleBlockedAction
            text: i18nc("@item:inmenu", "Show blocked devices")
            icon.name: "view-visible-symbolic"
            alwaysShowAsMenu: true
            checkable: true
            checked: Plasmoid.configuration.showBlockedDevicesInTray
            onTriggered: Plasmoid.configuration.showBlockedDevicesInTray = checked
        }
    ]

    PlasmaCore.Action {
        id: configureAction
        text: i18nc("@action:inmenu", "Configure &Bluetooth…")
        icon.name: "configure-symbolic"
        onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_bluetooth")
    }

    Component.onCompleted: {
        Plasmoid.setInternalAction("configure", configureAction);
    }
}
