import { mkdtemp, mkdir, rm, symlink, copyFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { isAbsolute, join } from "node:path";

const quickshell = Bun.which("qs") ?? Bun.which("quickshell");
if (!quickshell) throw new Error("Quickshell is required.");

const temporary = await mkdtemp(join(tmpdir(), "tahow-obsidian-preview-"));
try {
    const config = join(temporary, "tahow-shell");
    await mkdir(config);
    await Bun.write(join(config, "settings.json"), JSON.stringify({
        takeover: false,
        notifications: false,
        screenCapture: false,
        overrides: { island: { style: "obsidian", screenCapture: true } },
    }));

    const scene = join(temporary, "obsidian-preview.qml");
    await symlink(join(import.meta.dir, "../shell"), join(temporary, "shell"), "dir");
    await copyFile(join(import.meta.dir, "obsidian-preview.qml"), scene);

    const display = process.env.WAYLAND_DISPLAY;
    const runtime = process.env.XDG_RUNTIME_DIR;
    const waylandSocket = display && runtime && !isAbsolute(display) ? join(runtime, display) : display;

    const preview = Bun.spawn([quickshell, "-p", scene], {
        env: {
            ...process.env,
            WAYLAND_DISPLAY: waylandSocket,
            HYPRLAND_INSTANCE_SIGNATURE: "",
            XDG_CONFIG_HOME: temporary,
            XDG_CACHE_HOME: temporary,
            XDG_RUNTIME_DIR: temporary,
        },
        stdin: "ignore",
        stdout: "inherit",
        stderr: "inherit",
    });
    const close = () => preview.kill("SIGTERM");
    process.on("SIGINT", close);
    process.on("SIGTERM", close);
    try {
        console.log("Tahow Obsidian · Ctrl+C");
        const status = await preview.exited;
        process.exitCode = status === 143 || status === 130 ? 0 : status;
    } finally {
        process.off("SIGINT", close);
        process.off("SIGTERM", close);
    }
} finally {
    await rm(temporary, { recursive: true, force: true });
}
