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

    // Hyprland shortcut IPC for dashboard visibility & edit/lock mode:
    //   qs ipc call dashboard toggle
    //   qs ipc call dashboard toggleEdit
    IpcHandler {
        target: "dashboard"
        function toggle(): void { LayoutStore.toggleDashboardVisible(); }
        function toggleEdit(): void { LayoutStore.toggleEditMode(); }
    }
}
