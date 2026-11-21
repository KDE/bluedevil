/**
 * SPDX-FileCopyrightText: 2020 Nicolas Fella <nicolas.fella@gmx.de>
 * SPDX-FileCopyrightText: 2022 ivan tkachenko <me@ratijas.tk>
 * SPDX-FileCopyrightText: 2024 Shubham Arora <shubhamarora@protonmail.com>
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils

import org.kde.bluezqt as BluezQt
import org.kde.bluedevil.kcm
import org.kde.bluedevil.components as BluedevilComponents

import "script.js" as Script

KCMUtils.SimpleKCM {
    id: root

    required property BluezQt.Device device
    readonly property var batteryLabels: BluedevilComponents.BatteryUtils.batteryLabels(device)

    title: device.name

    QQC2.ButtonGroup { id: connectionPolicyGroup }

    Connections {
        target: root.device
        function onDeviceRemoved(device: BluezQt.Device): void {
            root.pop();
        }
    }

    Connections {
        target: root.device.adapter
        function onAdapterRemoved(adapter: BluezQt.Adapter): void {
            root.pop();
        }
        function onPoweredChanged(powered: bool): void {
            if (!powered) {
                root.pop();
            }
        }
    }

    function pop(): void {
        root.KCMUtils.ConfigModule.pop();
    }

    Connections {
        target: root.KCMUtils.ConfigModule
        function onNetworkAvailable(service: string, available: bool): void {
            switch (service) {
            case "dun":
                dunEntry.visible = available && root.device.connected;
                break;
            case "nap":
                napEntry.visible = available && root.device.connected;
                break;
            default:
                break;
            }
        }
    }

    Connections {
        target: root.device

        function onConnectedChanged(connected: bool): void {
            root.checkNetworkConnection();
        }
    }

    Component.onCompleted: {
        checkNetworkConnection();
    }

    function checkNetworkConnection(): void {
        KCMUtils.ConfigModule.checkNetworkConnection(device.uuids, device.address);
    }

    function makeCall(call: BluezQt.PendingCall): void {
        indicator.running = true
        call.finished.connect(call => {
            indicator.running = false
            if (call.error) {
                errorMessage.text = call.errorText
                errorMessage.visible = true
            }
        })
    }

    BluedevilComponents.ForgetDeviceDialog {
        id: forgetDeviceDialog

        parent: root.QQC2.Overlay.overlay

        onCall: call => {
            root.makeCall(call);
        }
    }

    headerPaddingEnabled: false // Let the InlineMessage touch the edges
    header: Kirigami.InlineMessage {
        id: errorMessage
        position: Kirigami.InlineMessage.Position.Header
        type: Kirigami.MessageType.Error
        showCloseButton: true
    }

    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            source: root.device.icon
            Layout.preferredWidth: Kirigami.Units.iconSizes.enormous
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignHCenter
        }

        Kirigami.Form {
            Layout.fillWidth: true
            Kirigami.FormGroup {
                Kirigami.FormEntry {
                    contentItem: QQC2.Button {
                        enabled: !indicator.running && !root.device.blocked
                        text: root.device.connected
                            ? i18nc("@action:button disconnect from device", "Disconnect")
                            : i18nc("@action:button connect to device", "Connect")
                        icon.name: root.device.connected ? "network-disconnect-symbolic" : "network-connect-symbolic"


                        onClicked: {
                            if (root.device.connected) {
                                root.makeCall(root.device.disconnectFromDevice())
                            } else {
                                root.makeCall(root.device.connectToDevice())
                            }
                        }
                    }

                    trailingItems: [
                        QQC2.BusyIndicator {
                            id: indicator
                            Layout.fillHeight: true
                            running: false
                            visible: running
                        }
                    ]
                    QQC2.ToolTip.text: i18nc("@info:tooltip", "Unblock the device first to be able to connect to it")
                    QQC2.ToolTip.visible: root.device.blocked && (hovered || activeFocus) // can't use visualFocus
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }

                Kirigami.FormSeparator { }
                Kirigami.FormEntry {
                    title: i18nc("@label type of device", "Type:")
                    contentItem: QQC2.Label {
                        text: Script.deviceTypeToString(root.device)
                    }
                }
                Kirigami.FormEntry {
                    title: i18nc("@label battery charge percentage of connected device", "Battery:")
                    visible: root.batteryLabels.length > 0
                    contentItem: QQC2.Label {
                        text: root.batteryLabels.join(" · ")
                    }
                }
                Kirigami.FormEntry {
                    title: i18nc("@label bluetooth adddess of connected device", "Address:")
                    contentItem: Kirigami.SelectableLabel {
                        text: root.device.address
                    }
                }
                Kirigami.FormEntry {
                    title: i18nc("@label name of the adapter used to connect to device", "Adapter:")
                    contentItem: QQC2.Label {
                        text: root.device.adapter.name
                    }
                }
                Kirigami.FormEntry {
                    contentItem: QQC2.TextField {
                        text: root.device.name
                        onTextEdited: root.device.name = text
                        Kirigami.FormData.label: i18nc("@label:textbox name of connected device, editable", "Name:")
                    }
                }
                Kirigami.FormEntry {
                    contentItem: QQC2.RadioButton {
                        text: i18nc("@option:check", "Allow device to connect automatically")
                        QQC2.ButtonGroup.group: connectionPolicyGroup
                        checked: root.device.trusted && !root.device.blocked
                        onToggled: {
                            if (checked) {
                                root.device.trusted = true;
                                root.device.blocked = false;
                            }
                        }
                    }
                }
                Kirigami.FormEntry {
                    contentItem: QQC2.RadioButton {
                        text: i18nc("@option:check", "Require manual connection")
                        QQC2.ButtonGroup.group: connectionPolicyGroup
                        checked: !root.device.trusted && !root.device.blocked
                        onToggled: {
                            if (checked) {
                                root.device.trusted = false;
                                root.device.blocked = false;
                            }
                        }
                    }
                }
                Kirigami.FormEntry {
                    contentItem: QQC2.RadioButton {
                        text: i18nc("@option:check", "Block all connections")
                        QQC2.ButtonGroup.group: connectionPolicyGroup
                        checked: root.device.blocked
                        onToggled: {
                            if (checked) {
                                root.device.trusted = false;
                                root.device.blocked = true;
                            }
                        }
                    }
                }

                Kirigami.FormSeparator { visible:  sendFileEntry.visible || napEntry.visible || dunEntry.visible}

                Kirigami.FormEntry {
                    id: sendFileEntry
                    visible: root.device.uuids.includes(BluezQt.Services.ObexObjectPush) && root.device.connected
                    contentItem: QQC2.Button {
                        icon.name: "document-share-symbolic"
                        text: i18nc("@action:button, send file to this device", "Send File")
                        onClicked: root.KCMUtils.ConfigModule.runSendFile(root.device.ubi)
                    }
                }
                Kirigami.FormEntry {
                    id: napEntry
                    visible: false
                    contentItem: QQC2.Button {
                        icon.name: "network-wireless-bluetooth-symbolic"
                        text: i18nc("@action:button", "Setup NAP Network…")
                        onClicked: root.KCMUtils.ConfigModule.setupNetworkConnection("nap", root.device.address, root.device.name)
                    }
                }

                Kirigami.FormEntry {
                    id: dunEntry
                    visible: false
                    contentItem: QQC2.Button {
                        icon.name: "network-wireless-bluetooth-symbolic"
                        text: i18nc("@action:button", "Setup DUN Network…")
                        onClicked: root.KCMUtils.ConfigModule.setupNetworkConnection("dun", root.device.address, root.device.name)
                    }
                }

                Kirigami.FormSeparator { }

                Kirigami.FormEntry {
                    contentItem: QQC2.Button {
                        action: ForgetDeviceAction {
                            dialog: forgetDeviceDialog
                            device: root.device
                            text: i18nc("@action:button Forget the Bluetooth device", "Forget");
                        }
                    }
                }
            }
        }
    }
}
