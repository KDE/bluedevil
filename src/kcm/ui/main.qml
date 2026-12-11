/**
 * SPDX-FileCopyrightText: 2020 Nicolas Fella <nicolas.fella@gmx.de>
 * SPDX-FileCopyrightText: 2021 Tom Zander <tom@flowee.org>
 * SPDX-FileCopyrightText: 2022 ivan tkachenko <me@ratijas.tk>
 * SPDX-FileCopyrightText: 2022 Nate Graham <nate@kde.org>
 * SPDX-FileCopyrightText: 2023 Ismael Asensio <isma.af@gmail.com>
 * SPDX-FileCopyrightText: 2024 Shubham Arora <shubhamarora@protonmail.com>
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

import org.kde.kirigami as Kirigami
import org.kde.kirigami.delegates as KD
import org.kde.kcmutils as KCMUtils

import org.kde.bluezqt as BluezQt
import org.kde.bluedevil.components as BluedevilComponents

import org.kde.plasma.private.bluetooth

import "script.js" as Script

KCMUtils.ScrollViewKCM {
    id: root

    actions: [
        Kirigami.Action {
            text: i18nc("@action:button", "Pair Device…")
            icon.name: "list-add-symbolic"
            onTriggered: root.KCMUtils.ConfigModule.runWizard(root)
            visible: BluezQt.Manager.bluetoothOperational
            displayHint: Kirigami.DisplayHint.KeepVisible
        },
        Kirigami.Action {
            text: i18nc("@action:button", "Configure…")
            icon.name: "configure-symbolic"
            onTriggered: root.KCMUtils.ConfigModule.push("General.qml")
            visible: BluezQt.Manager.bluetoothOperational
        },
        Kirigami.Action {
            id: toggleBluetoothAction
            text: i18nc("@option:check switch, as in, 'enable Bluetooth'", "Enabled")
            icon.name: "network-bluetooth-symbolic"
            checkable: true
            checked: BluezQt.Manager.bluetoothOperational
            visible: BluezQt.Manager.rfkill.state !== BluezQt.Rfkill.Unknown
            onToggled: root.toggleBluetooth()
            displayComponent: QQC2.Switch {
                action: toggleBluetoothAction
            }
        }
    ]

    function makeCall(call: BluezQt.PendingCall): void {
        busyIndicator.running = true
        call.finished.connect(call => {
            busyIndicator.running = false
            if (call.error) {
                errorMessage.text = call.errorText
                errorMessage.visible = true
            }
        })
    }

    Connections {
        target: root.KCMUtils.ConfigModule

        function onErrorOccured(errorText: string): void {
            errorMessage.text = errorText
            errorMessage.visible = true
        }
    }

    BluedevilComponents.ForgetDeviceDialog {
        id: forgetDeviceDialog

        parent: root.QQC2.Overlay.overlay

        onCall: call => {
            root.makeCall(call);
        }
    }

    implicitHeight: Kirigami.Units.gridUnit * 28
    implicitWidth: Kirigami.Units.gridUnit * 28

    function toggleBluetooth(): void {
        const enable = !BluezQt.Manager.bluetoothOperational;
        setBluetoothEnabled(enable);
    }

    function setBluetoothEnabled(enable: bool): void {
        BluezQt.Manager.bluetoothBlocked = !enable;

        BluezQt.Manager.adapters.forEach(adapter => {
            adapter.powered = enable;
        });
    }

    headerPaddingEnabled: false // Let the InlineMessage touch the edges
    header: Kirigami.InlineMessage {
        id: errorMessage
        position: Kirigami.InlineMessage.Position.Header
        type: Kirigami.MessageType.Error
        showCloseButton: true
    }

    view: ListView {
        id: list
        clip: true

        Kirigami.PlaceholderMessage {
            id: noBluetoothMessage
            // We cannot use the adapter count here because that can be zero when
            // bluetooth is disabled even when there are physical devices
            visible: BluezQt.Manager.rfkill.state === BluezQt.Rfkill.Unknown
            icon.name: "edit-none"
            text: i18nc("@info:status", "No Bluetooth adapters found")
            explanation: i18nc("@info:usagetip", "Connect an external Bluetooth adapter")
            width: parent.width - (Kirigami.Units.largeSpacing * 4)
            anchors.centerIn: parent
        }

        Kirigami.PlaceholderMessage {
            id: bluetoothDisabledMessage
            visible: BluezQt.Manager.operational && !BluezQt.Manager.bluetoothOperational && !noBluetoothMessage.visible
            icon.name: "network-bluetooth-inactive"
            text: i18nc("@info:status", "Bluetooth is disabled")
            width: parent.width - (Kirigami.Units.largeSpacing * 4)
            anchors.centerIn: parent

            helpfulAction: Kirigami.Action {
                icon.name: "network-bluetooth-symbolic"
                text: i18nc("@action:button helpfulAction enable bluetooth", "Enable")
                onTriggered: {
                    root.setBluetoothEnabled(true);
                }
            }
        }

        Kirigami.PlaceholderMessage {
            visible: !noBluetoothMessage.visible && !bluetoothDisabledMessage.visible && list.count === 0
            icon.name: "network-bluetooth-activated"
            text: i18nc("@info:status", "No devices paired")
            explanation: xi18nc("@info:usagetip", "Click <interface>Pair Device…</interface> to pair some")
            width: parent.width - (Kirigami.Units.largeSpacing * 4)
            anchors.centerIn: parent
        }

        model: BluezQt.Manager.bluetoothOperational ? devicesModel : null

        QQC2.BusyIndicator {
            id: busyIndicator
            running: false
            anchors.centerIn: parent
        }


        DevicesProxyModel {
            id: devicesModel
            sourceModel: BluezQt.DevicesModel { }
        }

        section.property: "Section"
        section.delegate: Kirigami.ListSectionHeader {
            required property string section

            width: ListView.view.width
            text: section
        }

        // TODO: Port to IconTitleSubtitleWithActionsDelegate if and when it exists
        delegate: QQC2.ItemDelegate {
            id: delegate

            required property var model

            width: ListView.view.width

            icon.name: model.Icon
            text: model.Name
            Accessible.description: root.infoText(model.Device)

            onClicked: root.KCMUtils.ConfigModule.push("Device.qml", { device: model.Device })

            contentItem: KD.IconTitleSubtitleWithActions {
                icon.name: delegate.icon.name
                title: delegate.text
                subtitle: delegate.Accessible.description

                selected: delegate.highlighted || delegate.down
                textFormat: Text.PlainText

                actions: [
                    Kirigami.Action {
                        text: {
                            if (delegate.model.Blocked) {
                                return i18nc("@action:button", "Unblock");
                            } else if (delegate.model.Connected) {
                                return i18nc("@action:button", "Disconnect");
                            } else {
                                return i18nc("@action:button", "Connect");
                            }
                        }
                        icon.name: {
                            if (delegate.model.Blocked) {
                                return "object-unlocked-symbolic";
                            } else if (delegate.model.Connected) {
                                return "network-disconnect-symbolic";
                            } else {
                                return "network-connect-symbolic";
                            }
                        }

                        onTriggered: {
                            if (delegate.model.Blocked) {
                                delegate.model.Device.blocked = false;
                            } else if (delegate.model.Connected) {
                                root.makeCall(delegate.model.Device.disconnectFromDevice())
                            } else {
                                root.makeCall(delegate.model.Device.connectToDevice())
                            }
                        }
                    },
                    ForgetDeviceAction {
                        dialog: forgetDeviceDialog
                        device: delegate.model.Device
                        tooltip: text
                        displayHint: Kirigami.DisplayHint.IconOnly
                    }
                ]
            }
        }
    }

    function infoText(device: BluezQt.Device): string {
        const labels = [];

        labels.push(Script.deviceTypeToString(device));

        const batteryLabels = BluedevilComponents.BatteryUtils.batteryLabels(device);
        for (const label of batteryLabels) {
            labels.push(label);
        }

        return labels.join(" · ");
    }
}
