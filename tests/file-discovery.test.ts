import { expect, test } from "bun:test";
import { mkdtemp, mkdir, rm, symlink, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

test("Spotlight discovers folders and files and previews local text with escaped paths", async () => {
    const home = await mkdtemp(join(tmpdir(), "tahow-discovery-"));
    try {
        const docs = join(home, "Documents");
        const folder = join(docs, "Relatórios");
        const report = join(folder, "Relatório #1.txt");
        await mkdir(folder, { recursive: true });
        await writeFile(report, "Prévia <b>em texto simples</b>");
        await writeFile(join(folder, ".relatório.txt"), "hidden");
        await symlink(report, join(docs, "relatório atalho.txt"));
        const search = Bun.spawnSync([process.execPath, "shell/bin/find-files.ts", "relatorio", pathToFileURL(docs).href],
            { env: { ...process.env, HOME: home } });
        expect(search.exitCode).toBe(0);
        const results = JSON.parse(search.stdout.toString()).matches;
        expect(results.map(({name, directory}: {name: string; directory: boolean}) => [name, directory]))
            .toEqual([["Relatórios", true], ["Relatório #1.txt", false]]);
        expect(results[1].fileUrl).toBe(pathToFileURL(report).href);
        const preview = Bun.spawnSync([process.execPath, "shell/bin/quick-look.ts", results[1].fileUrl, "text"]);
        expect(preview.exitCode).toBe(0);
        expect(preview.stdout.toString()).toBe("Prévia <b>em texto simples</b>");
    } finally {
        await rm(home, { recursive: true, force: true });
    }
});
