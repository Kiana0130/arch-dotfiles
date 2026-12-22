pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import "../themes"
import "../services"

// =============================================================================
// 08 • QUICK CONTROLS — WI-FI, BLUETOOTH, VOLUME, BRIGHTNESS & BATTERY
// =============================================================================
// Visual Source of Truth: Stitch `f` Wi-Fi Network Selector & Bluetooth Device Manager
// - Reuses shared event-driven SystemStatusService (PipeWire, Networking, BlueZ, UPower).
// - Full Wi-Fi manager: scan, SSID list, signal strength, security badge, connect,
//   disconnect, and masked transient password entry (NEVER saved in plaintext or logged).
// - Full Bluetooth manager: scan/discover, paired & discovered devices, device icons,
//   pair, connect, disconnect, and remove paired device via `bluetoothctl remove`.
// - Automatically stops active Wi-Fi/Bluetooth scanning when tab closes.
Item {
    id: root

    signal requestClose()

    // Brightness state via brightnessctl (refreshed ONLY on open & user action)
    property int brightnessPercent: -1
    property bool brightnessAvailable: false
    property string brightnessStatus: "Checking..."

    // Transient Wi-Fi password entry state (cleared immediately on submit/cancel)
    property var pendingWifiNetwork: null
    property string pendingWifiSsid: ""
    property bool wifiScanning: false
    property string actionFeedback: ""
    property bool feedbackIsError: false

    readonly property var wifiDevice: SystemStatusService.activeWifiDevice
    readonly property var btAdapter: SystemStatusService.btAdapter

    readonly property var sortedWifiNetworks: {
        const dev = root.wifiDevice;
        if (!dev || !dev.networks || !dev.networks.values) return [];
        const raw = dev.networks.values;
        const seen = {};
        const list = [];
        for (let i = 0; i < raw.length; i++) {
            const net = raw[i];
            if (!net || !net.name || net.name.trim().length === 0) continue;
            const key = net.name;
            const sig = (typeof net.signalStrength === "number")
                ? (net.signalStrength <= 1.0 ? Math.round(net.signalStrength * 100) : Math.round(net.signalStrength))
                : 0;
            if (seen[key] !== undefined) {
                if (net.connected || sig > seen[key].signal) {
                    seen[key] = { net: net, name: key, signal: sig };
                }
                continue;
            }
            seen[key] = { net: net, name: key, signal: sig };
        }
        const keys = Object.keys(seen);
        for (let j = 0; j < keys.length; j++) {
            list.push(seen[keys[j]]);
        }
        list.sort(function(a, b) {
            if (a.net.connected !== b.net.connected) return a.net.connected ? -1 : 1;
            if (a.net.known !== b.net.known) return a.net.known ? -1 : 1;
            return b.signal - a.signal;
        });
        return list;
    }

    readonly property var pairedBtDevices: {
        const model = SystemStatusService.btDevicesModel;
        const devs = (model && model.values) ? model.values : [];
        const out = [];
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i];
            if (d && (d.paired || d.bonded || d.connected)) {
                out.push(d);
            }
        }
        out.sort(function(a, b) {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            return (a.name || a.deviceName || "").localeCompare(b.name || b.deviceName || "");
        });
        return out;
    }

    readonly property var discoveredBtDevices: {
        const model = SystemStatusService.btDevicesModel;
        const devs = (model && model.values) ? model.values : [];
        const out = [];
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i];
            if (d && !d.paired && !d.bonded && !d.connected) {
                const nm = (d.name || d.deviceName || "").trim();
                if (nm.length > 0) {
                    out.push(d);
                }
            }
        }
        return out.slice(0, 12);
    }

    function securityLabel(net) {
        if (!net) return "";
        const sec = net.security;
        if (sec === WifiSecurityType.Open) return "Open";
        if (sec === WifiSecurityType.Wpa3SuiteB192 || sec === WifiSecurityType.Sae) return "WPA3";
        if (sec === WifiSecurityType.Wpa2Psk || sec === WifiSecurityType.Wpa2Eap) return "WPA2";
        if (sec === WifiSecurityType.WpaPsk || sec === WifiSecurityType.WpaEap) return "WPA";
        if (sec === WifiSecurityType.Owe) return "OWE";
        return "Secured";
    }

    function isSecuredNetwork(net) {
        return net && net.security !== WifiSecurityType.Open && net.security !== WifiSecurityType.Owe;
    }

    function wifiIconForSignal(sig) {
        if (sig >= 75) return "󰤨";
        if (sig >= 50) return "󰤥";
        if (sig >= 25) return "󰤢";
        return "󰤟";
    }

    function wifiStateText(net) {
        if (!net) return "";
        if (net.connected) return "Connected";
        if (net.state === ConnectionState.Connecting || net.stateChanging) return "Connecting...";
        if (net.state === ConnectionState.Disconnecting) return "Disconnecting...";
        return net.known ? "Saved" : "Available";
    }

    function btDeviceIcon(dev) {
        const ic = (dev && dev.icon ? dev.icon : "").toLowerCase();
        if (ic.indexOf("headset") !== -1 || ic.indexOf("headphone") !== -1) return "󰋋";
        if (ic.indexOf("keyboard") !== -1) return "󰌌";
        if (ic.indexOf("mouse") !== -1) return "󰍽";
        if (ic.indexOf("audio") !== -1 || ic.indexOf("speaker") !== -1) return "󰓃";
        if (ic.indexOf("phone") !== -1) return "󰏲";
        if (ic.indexOf("gaming") !== -1 || ic.indexOf("input") !== -1) return "󰊗";
        return "󰂯";
    }

    function btDeviceStatus(dev) {
        if (!dev) return "";
        if (dev.pairing) return "Pairing...";
        if (dev.state === BluetoothDeviceState.Connecting) return "Connecting...";
        if (dev.state === BluetoothDeviceState.Disconnecting) return "Disconnecting...";
        if (dev.connected) return "Connected";
        if (dev.paired) return "Paired";
        return "Available";
    }

    function triggerWifiScan() {
        root.wifiScanning = true;
        if (root.wifiDevice && typeof root.wifiDevice.scannerEnabled === "boolean") {
            root.wifiDevice.scannerEnabled = true;
        }
        nmRescanProc.exec(["nmcli", "device", "wifi", "rescan"]);
        wifiScanStopTimer.restart();
    }

    function connectWifiItem(net) {
        if (!net) return;
        root.feedbackIsError = false;
        if (net.connected) {
            net.disconnect();
            root.actionFeedback = "Disconnecting from " + net.name;
            return;
        }
        if (net.known || !root.isSecuredNetwork(net)) {
            net.connect();
            root.actionFeedback = "Connecting to " + net.name + "...";
            return;
        }
        // Prompt for transient masked password (never stored in plaintext)
        root.pendingWifiNetwork = net;
        root.pendingWifiSsid = net.name;
        wifiPassInput.text = "";
        Qt.callLater(function() {
            wifiPassInput.forceActiveFocus();
        });
    }

    function submitWifiPassword() {
        const net = root.pendingWifiNetwork;
        const ssid = root.pendingWifiSsid;
        const psk = wifiPassInput.text;
        // Clear input immediately so password never lingers in UI memory
        wifiPassInput.text = "";
        root.pendingWifiNetwork = null;
        root.pendingWifiSsid = "";
        if (!net || !psk || psk.length === 0) {
            return;
        }
        root.feedbackIsError = false;
        if (typeof net.connectWithPsk === "function") {
            net.connectWithPsk(psk);
            root.actionFeedback = "Authenticating with " + ssid + "...";
        } else {
            nmConnectProc.exec(["nmcli", "device", "wifi", "connect", ssid, "password", psk]);
            root.actionFeedback = "Connecting via NetworkManager to " + ssid + "...";
        }
    }

    function cancelWifiPassword() {
        wifiPassInput.text = "";
        root.pendingWifiNetwork = null;
        root.pendingWifiSsid = "";
    }

    function toggleBtScan() {
        if (!root.btAdapter || !root.btAdapter.enabled) return;
        root.btAdapter.discovering = !root.btAdapter.discovering;
        root.actionFeedback = root.btAdapter.discovering ? "Scanning for Bluetooth devices..." : "Bluetooth scan stopped";
    }

    function removeBtDevice(dev) {
        if (!dev || !dev.address) return;
        root.feedbackIsError = false;
        root.actionFeedback = "Removing " + (dev.name || dev.address) + "...";
        btRemoveProc.exec(["bluetoothctl", "remove", dev.address]);
    }

    function refreshBrightness() {
        brightnessQuery.exec(["brightnessctl", "-m"]);
    }

    function setBrightnessPercent(pct) {
        if (!root.brightnessAvailable) return;
        const clamped = Math.max(5, Math.min(100, Math.round(pct)));
        brightnessAction.exec(["brightnessctl", "set", clamped + "%"]);
    }

    Component.onCompleted: {
        root.refreshBrightness();
        SystemStatusService.refreshFallbackVolume();
        if (SystemStatusService.wifiEnabled) {
            root.triggerWifiScan();
        }
    }

    Component.onDestruction: {
        root.cancelWifiPassword();
        if (root.wifiDevice && typeof root.wifiDevice.scannerEnabled === "boolean") {
            root.wifiDevice.scannerEnabled = false;
        }
        if (root.btAdapter && root.btAdapter.discovering) {
            root.btAdapter.discovering = false;
        }
    }

    Timer {
        id: wifiScanStopTimer
        interval: 6000
        repeat: false
        onTriggered: {
            root.wifiScanning = false;
            if (root.wifiDevice && typeof root.wifiDevice.scannerEnabled === "boolean") {
                root.wifiDevice.scannerEnabled = false;
            }
        }
    }

    Process {
        id: nmRescanProc
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.wifiScanning = false;
            }
        }
    }

    Process {
        id: nmConnectProc
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.feedbackIsError = true;
                root.actionFeedback = "Wi-Fi authentication failed";
            } else {
                root.feedbackIsError = false;
                root.actionFeedback = "Connected via NetworkManager";
            }
        }
    }

    Process {
        id: btRemoveProc
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.feedbackIsError = false;
                root.actionFeedback = "Bluetooth device removed";
            } else {
                root.feedbackIsError = true;
                root.actionFeedback = "Failed to remove Bluetooth device";
            }
        }
    }

    Process {
        id: brightnessQuery
        stdout: StdioCollector {
            onStreamFinished: {
                const line = (text || "").trim().split("\n")[0] || "";
                const parts = line.split(",");
                if (parts.length >= 4 && parts[3].indexOf("%") !== -1) {
                    const parsed = parseInt(parts[3].replace("%", ""), 10);
                    if (!isNaN(parsed)) {
                        root.brightnessPercent = Math.max(0, Math.min(100, parsed));
                        root.brightnessAvailable = true;
                        root.brightnessStatus = parts[0];
                        return;
                    }
                }
                root.brightnessAvailable = false;
                root.brightnessStatus = "No backlight";
            }
        }
    }

    Process {
        id: brightnessAction
        onExited: function(exitCode) {
            if (exitCode === 0) root.refreshBrightness();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Row 1: Compact Volume, Brightness & Battery Bar ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            // Volume Control Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 54
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: SystemStatusService.audioMuted ? "󰖁 Muted" : "󰕾 Volume"
                            color: SystemStatusService.audioMuted ? RetroTokens.error : RetroTokens.textPrimary
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: 11
                            font.bold: true
                            Layout.fillWidth: true
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SystemStatusService.toggleMute() }
                        }
                        Text {
                            text: SystemStatusService.audioMuted ? "0%" : (SystemStatusService.volumePercent + "%")
                            color: RetroTokens.secondary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    Rectangle {
                        id: qcVolTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: RetroTokens.surfaceContainerHigh
                        border.width: 1
                        border.color: RetroTokens.primary
                        clip: true

                        Rectangle {
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                            width: Math.round(parent.width * Math.min(1.0, SystemStatusService.volumePercent / 100.0))
                            radius: 3
                            color: SystemStatusService.audioMuted ? RetroTokens.outlineVariant : RetroTokens.mustard
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                SystemStatusService.setVolumePercent((mouse.x / Math.max(1, qcVolTrack.width)) * 100);
                            }
                        }
                    }
                }
            }

            // Brightness Control Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 54
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline
                opacity: root.brightnessAvailable ? 1.0 : 0.55

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "󰃟 Brightness"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: 11
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        Text {
                            text: root.brightnessAvailable ? (root.brightnessPercent + "%") : "N/A"
                            color: RetroTokens.secondary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    Rectangle {
                        id: qcBrTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: RetroTokens.surfaceContainerHigh
                        border.width: 1
                        border.color: RetroTokens.primary
                        clip: true

                        Rectangle {
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                            width: root.brightnessAvailable ? Math.round(parent.width * (root.brightnessPercent / 100.0)) : 0
                            radius: 3
                            color: RetroTokens.caramel
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.brightnessAvailable
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                root.setBrightnessPercent((mouse.x / Math.max(1, qcBrTrack.width)) * 100);
                            }
                        }
                    }
                }
            }

            // Battery Summary Card
            Rectangle {
                visible: SystemStatusService.batteryPresent
                Layout.preferredWidth: 148
                implicitHeight: 54
                radius: RetroTokens.radiusSm
                color: SystemStatusService.batteryLow ? RetroTokens.errorContainer : RetroTokens.stickyCream
                border.width: RetroTokens.borderHairline
                border.color: SystemStatusService.batteryLow ? RetroTokens.error : RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: SystemStatusService.batteryCharging ? "󰂄 Battery" : "󰁹 Battery"
                            color: SystemStatusService.batteryLow ? RetroTokens.error : RetroTokens.success
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: 11
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        Text {
                            text: SystemStatusService.batteryPercent + "%"
                            color: SystemStatusService.batteryLow ? RetroTokens.error : RetroTokens.success
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }

                    Text {
                        text: SystemStatusService.batteryCharging
                            ? "Charging"
                            : (SystemStatusService.batteryFull ? "Fully Charged" : "On Battery")
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                    }
                }
            }
        }

        // --- Row 2: Two-Column Full Wi-Fi Selector (Left) + Bluetooth Manager (Right) ---
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceSm

            // ================= LEFT: WI-FI NETWORK SELECTOR =================
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    // Wi-Fi Header + Scan + Power Toggle
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            text: "󰤨 WI-FI"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: 12
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: SystemStatusService.wifiEnabled
                            implicitWidth: scanWifiTxt.implicitWidth + 12
                            implicitHeight: 22
                            radius: RetroTokens.radiusSm
                            color: root.wifiScanning ? RetroTokens.stickyYellow : RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: root.wifiScanning ? RetroTokens.primary : RetroTokens.outline

                            Text {
                                id: scanWifiTxt
                                anchors.centerIn: parent
                                text: root.wifiScanning ? "Scanning..." : "Scan"
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.triggerWifiScan() }
                        }

                        Rectangle {
                            implicitWidth: 42
                            implicitHeight: 22
                            radius: 11
                            color: SystemStatusService.wifiEnabled ? RetroTokens.mustard : RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: RetroTokens.primary

                            Text {
                                anchors.centerIn: parent
                                text: SystemStatusService.wifiEnabled ? "ON" : "OFF"
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SystemStatusService.toggleWifi();
                                    if (SystemStatusService.wifiEnabled) root.triggerWifiScan();
                                }
                            }
                        }
                    }

                    // Masked Transient Password Entry Prompt (shown only when connecting to unknown secured SSID)
                    Rectangle {
                        visible: root.pendingWifiSsid.length > 0
                        Layout.fillWidth: true
                        implicitHeight: 56
                        radius: RetroTokens.radiusSm
                        color: RetroTokens.stickyYellow
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.primary

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4

                            Text {
                                text: "Password for " + root.pendingWifiSsid
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: 10
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: 4
                                    color: RetroTokens.surfaceBright
                                    border.width: 1
                                    border.color: RetroTokens.primary

                                    TextInput {
                                        id: wifiPassInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: TextInput.Password
                                        color: RetroTokens.textPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                        clip: true
                                        Keys.onReturnPressed: root.submitWifiPassword()
                                        Keys.onEnterPressed: root.submitWifiPassword()
                                        Keys.onEscapePressed: function(event) {
                                            root.cancelWifiPassword();
                                            event.accepted = true;
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: 46
                                    implicitHeight: 24
                                    radius: 4
                                    color: RetroTokens.primary
                                    Text { anchors.centerIn: parent; text: "Join"; color: RetroTokens.textOnPrimary; font.family: RetroTokens.fontLabel; font.pixelSize: 10; font.bold: true }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.submitWifiPassword() }
                                }

                                Rectangle {
                                    implicitWidth: 22
                                    implicitHeight: 24
                                    radius: 4
                                    color: RetroTokens.surfaceBright
                                    border.width: 1
                                    border.color: RetroTokens.outline
                                    Text { anchors.centerIn: parent; text: "×"; color: RetroTokens.error; font.family: RetroTokens.fontMono; font.pixelSize: 11 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelWifiPassword() }
                                }
                            }
                        }
                    }

                    // Empty / Disabled Wi-Fi State
                    Item {
                        visible: !SystemStatusService.nativeNetworkReady || !SystemStatusService.wifiEnabled || root.sortedWifiNetworks.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: !SystemStatusService.nativeNetworkReady
                                ? "NetworkManager backend unavailable"
                                : (!SystemStatusService.wifiEnabled ? "Wi-Fi radio is off" : "No Wi-Fi networks found. Click Scan.")
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                        }
                    }

                    // Available Wi-Fi Networks List
                    ListView {
                        id: wifiList
                        visible: SystemStatusService.nativeNetworkReady && SystemStatusService.wifiEnabled && root.sortedWifiNetworks.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 5
                        clip: true
                        model: root.sortedWifiNetworks

                        delegate: Rectangle {
                            id: netRow
                            required property var modelData
                            readonly property var net: modelData.net
                            readonly property bool isConnected: net && net.connected
                            readonly property bool isConnecting: net && (net.state === ConnectionState.Connecting || net.stateChanging)

                            width: wifiList.width
                            implicitHeight: 44
                            radius: RetroTokens.radiusSm
                            color: netRow.isConnected
                                ? RetroTokens.stickyYellow
                                : (netRow.isConnecting ? RetroTokens.stickyCream : RetroTokens.surfaceContainerLow)
                            border.width: RetroTokens.borderHairline
                            border.color: (netRow.isConnected || netRow.isConnecting) ? RetroTokens.primary : RetroTokens.outline

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    text: root.wifiIconForSignal(netRow.modelData.signal)
                                    color: netRow.isConnected ? RetroTokens.primary : (netRow.isConnecting ? RetroTokens.caramel : RetroTokens.textMuted)
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 15
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: netRow.modelData.name
                                        color: RetroTokens.textPrimary
                                        font.family: RetroTokens.fontTitle
                                        font.pixelSize: RetroTokens.textBodySm
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: root.securityLabel(netRow.net) + " • " + netRow.modelData.signal + "% • " + root.wifiStateText(netRow.net)
                                        color: netRow.isConnected ? RetroTokens.success : RetroTokens.textMuted
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 9
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Rectangle {
                                    implicitWidth: netActTxt.implicitWidth + 12
                                    implicitHeight: 22
                                    radius: 4
                                    color: netRow.isConnected ? RetroTokens.surfaceBright : RetroTokens.mustard
                                    border.width: 1
                                    border.color: RetroTokens.primary

                                    Text {
                                        id: netActTxt
                                        anchors.centerIn: parent
                                        text: netRow.isConnected ? "Disconnect" : "Connect"
                                        color: RetroTokens.primary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.connectWifiItem(netRow.net)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ================= RIGHT: BLUETOOTH DEVICE MANAGER =================
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    // Bluetooth Header + Scan + Power Toggle
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            text: "󰂯 BLUETOOTH"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: 12
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: root.btAdapter && root.btAdapter.enabled
                            implicitWidth: scanBtTxt.implicitWidth + 12
                            implicitHeight: 22
                            radius: RetroTokens.radiusSm
                            color: (root.btAdapter && root.btAdapter.discovering) ? RetroTokens.stickyYellow : RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: (root.btAdapter && root.btAdapter.discovering) ? RetroTokens.primary : RetroTokens.outline

                            Text {
                                id: scanBtTxt
                                anchors.centerIn: parent
                                text: (root.btAdapter && root.btAdapter.discovering) ? "Discovering..." : "Scan"
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleBtScan() }
                        }

                        Rectangle {
                            implicitWidth: 42
                            implicitHeight: 22
                            radius: 11
                            color: (root.btAdapter && root.btAdapter.enabled) ? RetroTokens.mustard : RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: RetroTokens.primary

                            Text {
                                anchors.centerIn: parent
                                text: (root.btAdapter && root.btAdapter.enabled) ? "ON" : "OFF"
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SystemStatusService.toggleBluetooth()
                            }
                        }
                    }

                    // Disabled / No Adapter State
                    Item {
                        visible: !root.btAdapter || !root.btAdapter.enabled
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            text: !root.btAdapter ? "No BlueZ adapter detected" : "Bluetooth adapter is off"
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                        }
                    }

                    // Paired + Discovered Device Lists
                    Flickable {
                        id: btFlick
                        visible: root.btAdapter && root.btAdapter.enabled
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: btCol.implicitHeight
                        clip: true

                        ColumnLayout {
                            id: btCol
                            width: btFlick.width
                            spacing: 5

                            Text {
                                text: "PAIRED DEVICES (" + root.pairedBtDevices.length + ")"
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 9
                                font.bold: true
                            }

                            Text {
                                visible: root.pairedBtDevices.length === 0
                                text: "No paired devices yet"
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontBody
                                font.pixelSize: 11
                            }

                            Repeater {
                                model: root.pairedBtDevices

                                delegate: Rectangle {
                                    id: pDevCard
                                    required property var modelData
                                    readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting

                                    Layout.fillWidth: true
                                    implicitHeight: 42
                                    radius: RetroTokens.radiusSm
                                    color: pDevCard.modelData.connected
                                        ? RetroTokens.stickyYellow
                                        : (pDevCard.busy ? RetroTokens.stickyCream : RetroTokens.surfaceContainerLow)
                                    border.width: RetroTokens.borderHairline
                                    border.color: pDevCard.modelData.connected ? RetroTokens.primary : RetroTokens.outline

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        Text {
                                            text: root.btDeviceIcon(pDevCard.modelData)
                                            color: pDevCard.modelData.connected ? RetroTokens.primary : RetroTokens.caramel
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 15
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: pDevCard.modelData.name || pDevCard.modelData.deviceName || pDevCard.modelData.address
                                                color: RetroTokens.textPrimary
                                                font.family: RetroTokens.fontTitle
                                                font.pixelSize: RetroTokens.textBodySm
                                                font.bold: true
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: root.btDeviceStatus(pDevCard.modelData)
                                                    + (pDevCard.modelData.batteryAvailable
                                                        ? (" • " + Math.round(pDevCard.modelData.battery * 100) + "%")
                                                        : "")
                                                color: pDevCard.modelData.connected ? RetroTokens.success : RetroTokens.textMuted
                                                font.family: RetroTokens.fontMono
                                                font.pixelSize: 9
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: btConnTxt.implicitWidth + 10
                                            implicitHeight: 22
                                            radius: 4
                                            color: pDevCard.modelData.connected ? RetroTokens.surfaceBright : RetroTokens.mustard
                                            border.width: 1
                                            border.color: RetroTokens.primary

                                            Text {
                                                id: btConnTxt
                                                anchors.centerIn: parent
                                                text: pDevCard.modelData.connected ? "Disconn" : "Connect"
                                                color: RetroTokens.primary
                                                font.family: RetroTokens.fontLabel
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (pDevCard.modelData.connected) {
                                                        pDevCard.modelData.disconnect();
                                                    } else {
                                                        pDevCard.modelData.connect();
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: 20
                                            implicitHeight: 22
                                            radius: 4
                                            color: RetroTokens.surfaceBright
                                            border.width: 1
                                            border.color: RetroTokens.outlineVariant

                                            Text { anchors.centerIn: parent; text: "×"; color: RetroTokens.error; font.family: RetroTokens.fontMono; font.pixelSize: 11 }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.removeBtDevice(pDevCard.modelData)
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: root.discoveredBtDevices.length > 0 || (root.btAdapter && root.btAdapter.discovering)
                                Layout.topMargin: 4
                                text: "DISCOVERED (" + root.discoveredBtDevices.length + ")"
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 9
                                font.bold: true
                            }

                            Repeater {
                                model: root.discoveredBtDevices

                                delegate: Rectangle {
                                    id: dDevCard
                                    required property var modelData

                                    Layout.fillWidth: true
                                    implicitHeight: 38
                                    radius: RetroTokens.radiusSm
                                    color: RetroTokens.surfaceContainerLow
                                    border.width: RetroTokens.borderHairline
                                    border.color: RetroTokens.outlineVariant

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        Text {
                                            text: root.btDeviceIcon(dDevCard.modelData)
                                            color: RetroTokens.textMuted
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 14
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: dDevCard.modelData.name || dDevCard.modelData.deviceName || dDevCard.modelData.address
                                                color: RetroTokens.textPrimary
                                                font.family: RetroTokens.fontTitle
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: root.btDeviceStatus(dDevCard.modelData)
                                                color: RetroTokens.textMuted
                                                font.family: RetroTokens.fontMono
                                                font.pixelSize: 9
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: 42
                                            implicitHeight: 22
                                            radius: 4
                                            color: RetroTokens.surfaceContainer
                                            border.width: 1
                                            border.color: RetroTokens.outline

                                            Text { anchors.centerIn: parent; text: "Pair"; color: RetroTokens.textPrimary; font.family: RetroTokens.fontLabel; font.pixelSize: 10; font.bold: true }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    dDevCard.modelData.pair();
                                                    root.actionFeedback = "Pairing with " + (dDevCard.modelData.name || dDevCard.modelData.address) + "...";
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Footer feedback strip
        Text {
            visible: root.actionFeedback.length > 0
            text: root.actionFeedback
            color: root.feedbackIsError ? RetroTokens.error : RetroTokens.textMuted
            font.family: RetroTokens.fontMono
            font.pixelSize: 10
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
}
