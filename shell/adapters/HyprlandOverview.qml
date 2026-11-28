import QtQuick
import Quickshell
import Quickshell.Io
import ".." as Tahow

Item {
    id: root
    readonly property bool available: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    property bool active: false

    function dispatch(lua, legacy) {
        if (!available || selection.running) return;
        selection.command = ["hyprctl", "eval", "hl.dispatch(" + lua + ")"];
        selection.legacy = legacy;
        selection.running = true;
    }
    function activate(address) {
        if (/^0x[0-9a-f]+$/i.test(address)) {
            const selector = "address:" + address;
            dispatch('hl.dsp.focus({ window = "' + selector + '" })', ["focuswindow", selector]);
        }
    }
    function activateWorkspace(workspace) {
        if (workspace.name === "special" || workspace.name.startsWith("special:")) {
            const name = workspace.name.slice(8);
            dispatch("hl.dsp.workspace.toggle_special(" + luaString(name) + ")", ["togglespecialworkspace", name]);
        } else {
            const selector = workspace.id > 0 ? String(workspace.id) : "name:" + workspace.name;
            dispatch("hl.dsp.focus({ workspace = " + luaString(selector) + " })", ["workspace", selector]);
        }
    }
    function luaString(value) {
        return '"' + value.replace(/["\\\x00-\x1f]/g, character =>
            "\\" + String(character.charCodeAt(0)).padStart(3, "0")) + '"';
    }
    Process {
        id: selection
        property var legacy: []
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "ok")
                Quickshell.execDetached(["hyprctl", "dispatch", ...selection.legacy])
        }
    }
    property var workspaces: []
    property var clients: []
    function refresh() {
        workspaceQuery.running = true;
        clientQuery.running = true;
    }
    function updated(previous, output) {
        try {
            const data = JSON.parse(output);
            return Array.isArray(data) && JSON.stringify(data) !== JSON.stringify(previous) ? data : previous;
        } catch (_) {
            return previous;
        }
    }
    onActiveChanged: {
        if (active && available) refresh();
        else {
            workspaceQuery.running = false;
            clientQuery.running = false;
            workspaces = [];
            clients = [];
        }
    }
    readonly property var entries: {
        const grouped = [];
        for (const workspace of workspaces.slice().sort((a, b) => a.id - b.id)) {
            grouped.push({ name: workspace.name, glyph: "desktop_windows",
                workspace: { id: workspace.id, name: workspace.name },
                comment: Tahow.I18n.tr("Workspace") + " · " + workspace.monitor });
            for (const client of clients) {
                if (!client.mapped || client.hidden || client.workspace.id !== workspace.id) continue;
                grouped.push({ name: client.title || client.class || client.address, glyph: "monitor",
                    icon: DesktopEntries.byId(client.class || "")?.icon || "",
                    comment: workspace.name + " · " + client.class, windowAddress: client.address });
            }
        }
        return grouped;
    }
    Process {
        id: workspaceQuery
        command: ["hyprctl", "-j", "workspaces"]
        stdout: StdioCollector { onStreamFinished: if (root.active) root.workspaces = root.updated(root.workspaces, text) }
    }
    Process {
        id: clientQuery
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector { onStreamFinished: if (root.active) root.clients = root.updated(root.clients, text) }
    }
    Timer { interval: 1500; running: root.active && root.available; repeat: true; onTriggered: root.refresh() }
}
