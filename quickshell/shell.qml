import Quickshell
import Quickshell.Io
import "./services"
import "./dashboard"
import "./utility"

ShellRoot {
    id: root

    // Core desktop dashboard layer (WlrLayer.Bottom)
    DashboardCore {}

    // Core Dynamic Island utility center (WlrLayer.Top)
    Island {}

    // Lightweight Cozy Retro Volume / Brightness / Mic OSD (WlrLayer.Overlay, click-through)
    Osd {}

    // Hyprland shortcut IPC for dashboard visibility, edit/resize mode & widget recovery:
    //   qs ipc call dashboard toggle|toggleEdit|showWidget <id>|hideWidget <id>|showAll|status
    IpcHandler {
        target: "dashboard"
        function toggle(): void { LayoutStore.toggleDashboardVisible(); }
        function toggleEdit(): void { LayoutStore.toggleEditMode(); }
        function showWidget(widgetId: string): void { LayoutStore.setWidgetVisible(widgetId, true); }
        function hideWidget(widgetId: string): void { LayoutStore.setWidgetVisible(widgetId, false); }
        function showAll(): void { LayoutStore.showAllWidgets(); }
        function status(): string {
            return JSON.stringify({
                dashboardVisible: LayoutStore.dashboardVisible,
                editMode: LayoutStore.editMode,
                hiddenWidgetCount: LayoutStore.hiddenWidgetCount
            });
        }
    }

    // Centralized SettingsStore IPC:
    //   qs ipc call settings status|reset
    IpcHandler {
        target: "settings"
        function reset(): void { SettingsStore.resetDefaults(); }
        function status(): string {
            return JSON.stringify({
                loaded: SettingsStore.loaded,
                corrupted: SettingsStore.corrupted,
                path: SettingsStore.settingsPath,
                preferences: SettingsStore.exportSnapshot()
            });
        }
    }
}
