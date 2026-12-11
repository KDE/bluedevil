/**
 * SPDX-FileCopyrightText: 2020 Nicolas Fella <nicolas.fella@gmx.de>
 * SPDX-FileCopyrightText: 2024 ivan tkachenko <me@ratijas.tk>
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

pragma ComponentBehavior: Bound

import QtQuick
import org.kde.bluezqt as BluezQt
import org.kde.kirigami as Kirigami

QtObject {
    id: root

    required property Item parent

    // Optional function property for applet to register calls
    property var registerCallForDeviceUbi: null

    function open(device: BluezQt.Device): void {
        const dialog = dialogComponent.createObject(this, { device, deviceName: device.name }) as Kirigami.PromptDialog;
        dialog.open();
    }

    signal call(BluezQt.PendingCall call)

    readonly property Component __dialogComponent: Component {
        id: dialogComponent

        Kirigami.PromptDialog {
            id: dialog

            required property BluezQt.Device device
            // Not bound to the device: it can be gone while the dialog is still closing
            required property string deviceName

            title: i18ndc("bluedevil", "@title:window dialog tilte", "Forget this Device?")
            subtitle: i18ndc("bluedevil", "@info %1 is device name", "Are you sure you want to forget \"%1\"?", deviceName)

            parent: root.parent
            showCloseButton: false

            // Need to use fully custom actions because it's not possible to override
            // the text and icon of a single standardbutton, and if we use just a
            // custom action for that one, then it's in the wrong visual position
            // relative to the StandardButton-provided Cancel button
            standardButtons: Kirigami.Dialog.NoButton
            customFooterActions: [
                Kirigami.Action {
                    text: i18ndc("bluedevil", "@action:button", "Forget Device")
                    icon.name: "edit-delete-remove-symbolic"
                    onTriggered: {
                        dialog.accept();
                    }
                },
                Kirigami.Action {
                    id: cancelAction
                    text: i18ndc("bluedevil", "@action:button", "Cancel")
                    icon.name: "dialog-cancel-symbolic"
                    onTriggered: {
                        dialog.reject();
                    }
                    shortcut: StandardKey.Cancel
                }
            ]

            // Safe defaults
            onOpened: customFooterButton(cancelAction)?.forceActiveFocus(Qt.PopupFocusReason)

            onAccepted: {
                const pendingCall = device.adapter.removeDevice(device);
                // If the applet provides a registration function, use it
                if (root.registerCallForDeviceUbi && typeof root.registerCallForDeviceUbi === "function") {
                    root.registerCallForDeviceUbi(pendingCall, device.ubi);
                }
                root.call(pendingCall);
            }

            onClosed: destroy()

            contentData: [
                Connections {
                    target: dialog.device
                    function onDeviceRemoved(device: BluezQt.Device): void {
                        dialog.reject();
                    }
                },
                Connections {
                    target: dialog.device?.adapter ?? null
                    function onAdapterRemoved(adapter: BluezQt.Adapter): void {
                        dialog.reject();
                    }
                    function onPoweredChanged(powered: bool): void {
                        if (!powered) {
                            dialog.reject();
                        }
                    }
                }
            ]
        }
    }
}
