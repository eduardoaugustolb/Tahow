import { expect, test } from "bun:test";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

test("login-screen sends the desktop account to the SDDM theme installer", () => {
    const temp = mkdtempSync(join(tmpdir(), "tahow-login-"));
    try {
        const result = Bun.spawnSync(["bash", "-euo", "pipefail", "-c", String.raw`
            export PATH="$1:$PATH"
            printf '#!/bin/sh\nexit 99\n' > "$1/bun"
            cat > "$1/sudo" <<'MOCK'
#!/bin/sh
printf '%s\n' "$@"
MOCK
            chmod +x "$1/bun" "$1/sudo"
            bash install.sh --login-screen
        `, "tahow-test", temp]);
        expect(result.stderr.toString()).toBe("");
        expect(result.exitCode).toBe(0);
        expect(result.stdout.toString().trim().split("\n")).toEqual([
            join(temp, "bun"),
            join(process.cwd(), "tools/install-login.ts"),
            "--user",
            Bun.spawnSync(["id", "-un"]).stdout.toString().trim(),
        ]);
    } finally {
        rmSync(temp, { recursive: true, force: true });
    }
});

test("start-shell starts the shell detached once and reuses a running instance", () => {
    const temp = mkdtempSync(join(tmpdir(), "tahow-start-"));
    try {
        const result = Bun.spawnSync(["bash", "-euo", "pipefail", "-c", String.raw`
            export PATH="$1/bin:$PATH" TAHOW_TEST="$1"
            mkdir -p "$1/bin" "$1/tahow-shell/bin"
            cp shell/bin/start-shell.sh "$1/tahow-shell/bin/"

            cat > "$1/bin/qs" <<'MOCK'
#!/bin/sh
set -eu
case "$1" in
    list)
        test "$2" = "-p"
        if [ -e "$TAHOW_TEST/running" ]; then printf 'Instance mock\n'; fi
        ;;
    -p)
        test "$2" = "$TAHOW_TEST/tahow-shell/shell.qml"
        test "$3 $4" = "ipc show"
        test -e "$TAHOW_TEST/running"
        ;;
    --help)
        printf '%s\n' '  -d, --daemonize  Detach from the controlling terminal.'
        ;;
    -n)
        printf '%s\n' "$*" >> "$TAHOW_TEST/spawns"
        test "$*" = "-n -d -p $TAHOW_TEST/tahow-shell/shell.qml"
        touch "$TAHOW_TEST/running"
        ;;
esac
MOCK
            chmod +x "$1/bin/qs"

            sh "$1/tahow-shell/bin/start-shell.sh"
            sh "$1/tahow-shell/bin/start-shell.sh"

            test "$(wc -l < "$1/spawns")" -eq 1
            test "$(cat "$1/spawns")" = "-n -d -p $1/tahow-shell/shell.qml"
        `, "tahow-test", temp]);
        expect(result.stderr.toString()).toBe("");
        expect(result.exitCode).toBe(0);
    } finally {
        rmSync(temp, { recursive: true, force: true });
    }
});

test("Ryoku autostart removes launches now owned by the Tahow module", () => {
    const temp = mkdtempSync(join(tmpdir(), "tahow-autostart-"));
    try {
        const result = Bun.spawnSync(["bash", "-euo", "pipefail", "-c", String.raw`
            HYPR_DIR="$1/config space/hypr"
            BOLD= DIM= RESET= SUCCESS= GRAY=
            success_item() { :; }
            mkdir -p "$HYPR_DIR/config"

            cat > "$HYPR_DIR/config/autostart.lua" <<'LUA'
-- Auto-start config
hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    hl.exec_cmd("sh '/config space/tahow-shell/bin/start-shell.sh'")
    hl.exec_cmd("sh -c 'pgrep -f tahow-shell/shell.qml >/dev/null || qs -p ~/.config/tahow-shell/shell.qml >/dev/null 2>&1 &'")
    hl.exec_cmd("xhost +SI:localuser:root")
end)
LUA

            source <(sed -n '/^configure_ryoku_autostart() {$/,/^}$/p' install.sh)
            configure_ryoku_autostart

            file="$HYPR_DIR/config/autostart.lua"
            test -z "$(grep -F 'tahow-shell/' "$file")"
            grep -Fq 'hl.exec_cmd("dbus-update-activation-environment --systemd --all")' "$file"
            grep -Fq 'hl.exec_cmd("xhost +SI:localuser:root")' "$file"

            cp "$file" "$1/first"
            configure_ryoku_autostart
            cmp "$file" "$1/first"
        `, "tahow-test", temp]);
        expect(result.stderr.toString()).toBe("");
        expect(result.exitCode).toBe(0);
    } finally {
        rmSync(temp, { recursive: true, force: true });
    }
});
