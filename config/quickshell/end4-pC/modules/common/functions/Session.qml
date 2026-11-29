pragma Singleton
import Quickshell
import qs.services
import qs.modules.common

Singleton {
    id: root

    function closeAllWindows() {
        HyprlandData.windowList.map(w => w.pid).forEach(pid => {
            Quickshell.execDetached(["kill", pid]);
        });
    }

    function changePassword() {
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.changePassword}`]);
    }

    function lock() {
        if (WM.compositor === "niri") {
            Quickshell.execDetached(["qs", "-c", "end4-pC", "ipc", "call", "lock", "activate"]);
        } else {
            Quickshell.execDetached(["loginctl", "lock-session"]);
        }
    }

    function suspend() {
        // Sleep means S3 here, on purpose. Be aware: this machine cannot restore
        // the display from S3 (nvidia-drm "Flip event timeout on head 0"), so
        // windows usually come back blank and single-instance apps then refuse
        // to reopen. Use Hibernate below when the session must survive.
        // Plain first, then force if a block inhibitor refuses it.
        Quickshell.execDetached(["bash", "-c", "systemctl suspend --no-block || systemctl suspend -i --no-block || loginctl suspend -i"]);
    }

    function logout() {
        closeAllWindows();
        if (WM.compositor === "niri") {
            Quickshell.execDetached(["niri", "msg", "action", "quit"]);
        } else {
            Quickshell.execDetached(["pkill", "-i", "Hyprland"]);
        }
    }

    function launchTaskManager() {
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.taskManager}`]);
    }

    function hibernate() {
        // Same -i variant as suspend(): a block inhibitor (agent run, download)
        // must not silently turn this into a no-op.
        Quickshell.execDetached(["bash", "-c", `systemctl hibernate -i --no-block || loginctl hibernate -i`]);
    }

    function poweroff() {
        closeAllWindows();
        Quickshell.execDetached(["bash", "-c", `systemctl poweroff || loginctl poweroff`]);
    }

    function reboot() {
        closeAllWindows();
        Quickshell.execDetached(["bash", "-c", `reboot || loginctl reboot`]);
    }

    function rebootToFirmware() {
        closeAllWindows();
        Quickshell.execDetached(["bash", "-c", `systemctl reboot --firmware-setup || loginctl reboot --firmware-setup`]);
    }
}
