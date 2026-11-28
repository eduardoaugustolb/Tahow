import { lstat, opendir } from "node:fs/promises";
import { homedir } from "node:os";
import { basename, dirname, join, relative } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const [query = "", ...locations] = process.argv.slice(2);
const fold = (value: string) => value.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
const terms = fold(query).trim().split(/\s+/);
const home = homedir();
const directories = [...new Set(locations.map(location => fileURLToPath(location)))].filter(path => {
    const local = relative(home, path);
    return local && local !== ".." && !local.startsWith("../");
});
const matches = [];
let visited = 0;
const deadline = performance.now() + 1200;
// shortcut: each search scans a bounded set of user folders, add an index when larger libraries need exhaustive results.
for (const path of directories) {
    if (visited >= 30000 || matches.length >= 60 || performance.now() > deadline) break;
    if (!(await lstat(path).catch(() => null))?.isDirectory()) continue;
    const directory = await opendir(path).catch(() => null);
    if (!directory) continue;
    try {
        for await (const entry of directory) {
            if (++visited >= 30000 || matches.length >= 60 || performance.now() > deadline) break;
            if (entry.name.startsWith(".") || !(entry.isDirectory() || entry.isFile())) continue;
            const child = join(path, entry.name);
            if (entry.isDirectory()) directories.push(child);
            const name = basename(child);
            if (terms.every(term => fold(name).includes(term))) {
                matches.push({ name, comment: dirname(child), fileUrl: pathToFileURL(child).href,
                    glyph: entry.isDirectory() ? "folder" : "description", directory: entry.isDirectory() });
            }
        }
    } catch (error) {
        if (!(error instanceof Error) || !("code" in error)) throw error;
    }
}
console.log(JSON.stringify({ query, matches }));
