pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower

// Event-driven system status singleton shared by Floating Top Rail and QuickControls.
// Uses native Quickshell 0.3.2 APIs (PipeWire, Networking, Bluetooth, UPower) with
// zero continuous polling and a single shared PwObjectTracker.
QtObject {
    id: root

    // --- Audio (PipeWire primary, wpctl one-shot fallback only if PipeWire unavailable) ---
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool nativeAudioReady: Pipewire.ready && root.sink !== null && root.sink.ready && root.sink.audio !== null

    property real fallbackVolume: 0.0
    property bool fallbackMuted: false
    property bool fallbackAudioChecked: false

    readonly property int volumePercent: {
        if (root.nativeAudioReady) {
            return Math.round(Math.max(0, Math.min(1.5, root.sink.audio.volume)) * 100);
        }
        return Math.round(Math.max(0, Math.min(1.5, root.fallbackVolume)) * 100);
    }

    readonly property bool audioMuted: root.nativeAudioReady
        ? root.sink.audio.muted
        : root.fallbackMuted

    readonly property string sinkLabel: root.nativeAudioReady
        ? (root.sink.description || root.sink.name || "PipeWire Sink")
        : (root.fallbackAudioChecked ? "wpctl fallback" : "Audio unavailable")

    // --- Network (Quickshell.Networking / NetworkManager) ---
    readonly property bool nativeNetworkReady: Networking.backend !== NetworkBackendType.None

    readonly property var activeWifiDevice: {
        const devs = Networking.devices ? Networking.devices.values : [];
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].type === DeviceType.Wifi) {
                return devs[i];
            }
        }
        return null;
    }

    readonly property var activeWiredDevice: {
        const devs = Networking.devices ? Networking.devices.values : [];
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].type === DeviceType.Wired && devs[i].connected) {
                return devs[i];
            }
        }
        return null;
    }

    readonly property bool wifiEnabled: root.nativeNetworkReady && Networking.wifiEnabled
    readonly property bool wiredConnected: root.activeWiredDevice !== null

    readonly property var connectedWifiNetwork: {
        const dev = root.activeWifiDevice;
        if (!dev || !dev.networks) {
            return null;
        }
        const nets = dev.networks.values;
        for (let i = 0; i < nets.length; i++) {
            if (nets[i] && nets[i].connected) {
                return nets[i];
            }
        }
        return null;
    }

    readonly property bool wifiConnected: root.connectedWifiNetwork !== null
    readonly property string connectedWifiName: root.connectedWifiNetwork ? (root.connectedWifiNetwork.name || "") : ""
    readonly property int wifiSignalPercent: {
        const net = root.connectedWifiNetwork;
        if (!net || typeof net.signalStrength !== "number") {
            return 0;
        }
        const raw = net.signalStrength;
        return raw <= 1.0 ? Math.round(Math.max(0, Math.min(1, raw)) * 100) : Math.round(Math.max(0, Math.min(100, raw)));
    }

    // --- Bluetooth (Quickshell.Bluetooth / BlueZ) ---
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btDevicesModel: Bluetooth.devices
    readonly property bool bluetoothAvailable: root.btAdapter !== null
    readonly property bool bluetoothEnabled: root.btAdapter !== null && root.btAdapter.enabled

    readonly property int btConnectedCount: {
        const model = root.btDevicesModel;
        const devs = (model && model.values) ? model.values : [];
        let count = 0;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].connected) {
                count++;
            }
        }
        return count;
    }

    // --- Battery (Quickshell.Services.UPower) ---
    readonly property var batteryDevice: UPower.displayDevice
    readonly property bool batteryPresent: root.batteryDevice !== null
        && root.batteryDevice.ready
        && root.batteryDevice.isPresent
        && (root.batteryDevice.isLaptopBattery || root.batteryDevice.type === UPowerDeviceType.Battery)

    readonly property int batteryPercent: {
        if (!root.batteryPresent) {
            return -1;
        }
        const raw = root.batteryDevice.percentage;
        if (typeof raw !== "number" || isNaN(raw)) {
            return -1;
        }
        // UPowerDevice.percentage in Quickshell is normalized 0.0..1.0; guard > 1.0 just in case
        const pct = raw <= 1.0 ? Math.round(raw * 100) : Math.round(raw);
        return Math.max(0, Math.min(100, pct));
    }

    readonly property bool batteryCharging: root.batteryPresent
        && (root.batteryDevice.state === UPowerDeviceState.Charging
            || root.batteryDevice.state === UPowerDeviceState.PendingCharge)

    readonly property bool batteryFull: root.batteryPresent
        && (root.batteryDevice.state === UPowerDeviceState.FullyCharged || root.batteryPercent >= 99)

    readonly property bool batteryLow: root.batteryPresent
        && !root.batteryCharging
        && root.batteryPercent >= 0
        && root.batteryPercent <= 20

    // --- Actions ---
    function setVolumePercent(pct) {
        const clamped = Math.max(0, Math.min(100, Math.round(pct)));
        if (root.nativeAudioReady) {
            root.sink.audio.volume = clamped / 100.0;
            return true;
        }
        root._wpctlAction.exec(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (clamped / 100.0).toFixed(2)]);
        return false;
    }

    function adjustVolume(deltaPct) {
        return root.setVolumePercent(root.volumePercent + deltaPct);
    }

    function toggleMute() {
        if (root.nativeAudioReady) {
            root.sink.audio.muted = !root.sink.audio.muted;
        } else {
            root._wpctlAction.exec(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
        }
    }

    function refreshFallbackVolume() {
        if (!root.nativeAudioReady && !root._wpctlQuery.running) {
            root._wpctlQuery.exec(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]);
        }
    }

    function toggleWifi() {
        if (root.nativeNetworkReady) {
            Networking.wifiEnabled = !Networking.wifiEnabled;
            return true;
        }
        return false;
    }

    function toggleBluetooth() {
        if (root.btAdapter) {
            root.btAdapter.enabled = !root.btAdapter.enabled;
            return true;
        }
        return false;
    }

    // Single shared tracker for default PipeWire audio sink
    property PwObjectTracker _audioTracker: PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    property Process _wpctlQuery: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (text || "").trim();
                const m = raw.match(/Volume:\s*([0-9.]+)/);
                if (m) {
                    root.fallbackVolume = parseFloat(m[1]);
                    root.fallbackMuted = raw.indexOf("[MUTED]") !== -1;
                    root.fallbackAudioChecked = true;
                }
            }
        }
    }

    property Process _wpctlAction: Process {
        onExited: root.refreshFallbackVolume()
    }
}
