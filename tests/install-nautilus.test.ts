import { expect, test } from "bun:test";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";

const fixture = String.raw`
    set -Eeuo pipefail
    trap 'printf "Unexpected rollback\n"' ERR
    STATE_DIR="$1/state"
    TAHOW_SRC="$PWD"
    fixture_cache="$1/fixture_cache"
    database="$1/database"
    scenario="$3"
    calls="$1/calls"
    mkdir -p "$fixture_cache"
    printf '%s\n' "$2" > "$database"
    : > "$calls"

    warn_item() { :; }
    success_item() { :; }
    pacman-conf() {
        if [[ "$*" == CacheDir ]]; then printf '%s\n' "$fixture_cache"; return; fi
        printf '%s\n' '[options]' 'SigLevel = Required' '[core]' \
            'Server = https://broken.example/repo' 'Server = https://working.example/repo'
    }
    makepkg() {
        if [[ "$1" == --printsrcinfo ]]; then printf '\tmakedepends = glib2-devel\n'; return; fi
        if [[ "$scenario" == mirror && ! -f "$STATE_DIR/dependencies" ]]; then
            echo 'erro: falha ao obter o arquivo "glib2-devel.pkg.tar.zst.sig" de broken.example : Maximum file size exceeded' >&2
            return 1
        fi
        printf 'nautilus 51.1-900.1\n' > nautilus-51.1-900.1-x86_64.pkg.tar.zst
    }
    pacman() {
        case "$1" in
            -T) printf '%s\n' glib2-devel; return 127 ;;
            -Q) [[ -s "$database" ]] && cat "$database" ;;
            -Qi) echo 'Architecture    : x86_64' ;;
            -Qd) [[ "$scenario" == dependency ]] ;;
            -Qoq) [[ "$(cat "$database")" == 'nautilus 51.1-900.1' ]] && echo nautilus ;;
            -Qp) cat "$3" ;;
            -Qip) echo 'Architecture    : x86_64' ;;
            -Sp) echo 'nautilus 51.2-1' ;;
        esac
    }
    sudo() {
        [[ "$1" == pacman ]]
        shift
        printf '%s\n' "$*" >> "$calls"
        case "$1" in
            --config)
                [[ "$#" == 8 && "$8" == glib2-devel ]] || return 1
                ! grep -q 'broken.example' "$2" || return 1
                grep -q 'working.example' "$2" && grep -q 'SigLevel = Required' "$2" || return 1
                touch "$STATE_DIR/dependencies"
                ;;
            -U)
                if [[ -e "$STATE_DIR/fail" ]]; then return 1; fi
                cat "$(printf "%s\n" "$@" | tail -n 1)" > "$database"
                ;;
            -R) : > "$database" ;;
            *) return 1 ;;
        esac
    }
    source <(sed -n '/^nautilus_package_origin() {$/,/^uninstall_tahow() {$/ { /^uninstall_tahow() {$/!p; }' install.sh)

    case "$3" in
        dependency)
            cp "$database" "$fixture_cache/nautilus-51.1-1-x86_64.pkg.tar.zst"
            install_tahow_nautilus
            original=$(cat "$STATE_DIR/nautilus/restore")
            install_tahow_nautilus
            [[ "$(cat "$STATE_DIR/nautilus/restore")" == "$original" ]]
            touch "$STATE_DIR/fail"
            ! restore_tahow_nautilus
            [[ -f "$STATE_DIR/nautilus/restore" ]]
            rm "$STATE_DIR/fail"
            restore_tahow_nautilus
            [[ "$(cat "$database")" == "$2" ]]
            grep -q -- --asdeps "$calls"
            ;;
        absent|mirror)
            install_tahow_nautilus
            restore_tahow_nautilus
            [[ ! -s "$database" ]]
            grep -q -- '-R --noconfirm nautilus' "$calls"
            ;;
        missing)
            ! install_tahow_nautilus
            [[ "$(cat "$database")" == "$2" ]]
            [[ ! -s "$calls" ]]
            ;;
    esac
    [[ ! -e "$STATE_DIR/nautilus/restore" ]]
`;

for (const [scenario, original] of [
    ["dependency", "nautilus 51.1-1"],
    ["absent", ""],
    ["mirror", ""],
    ["missing", "nautilus 51.1-1"],
]) {
    test(`Nautilus package lifecycle handles ${scenario}`, () => {
        const directory = mkdtempSync(`${tmpdir()}/tahow-nautilus-test-`);
        try {
            const result = Bun.spawnSync(["bash", "-c", fixture, "tahow-test", directory, original, scenario]);
            expect(result.stderr.toString()).toBe("");
            if (scenario === "mirror") expect(result.stdout.toString()).not.toContain("Unexpected rollback");
            expect(result.exitCode).toBe(0);
        } finally {
            rmSync(directory, { recursive: true, force: true });
        }
    });
}
