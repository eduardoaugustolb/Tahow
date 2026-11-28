import { constants } from "node:fs";
import { open } from "node:fs/promises";
import { fileURLToPath } from "node:url";

const [url, kind] = process.argv.slice(2);
const path = fileURLToPath(url);
// Open nonblocking so a stale bookmark to a FIFO cannot hang the preview.
const file = await open(path, constants.O_RDONLY | constants.O_NONBLOCK);
try {
    if (!(await file.stat()).isFile()) process.exitCode = 1;
    else if (kind === "pdf") {
        const converter = Bun.spawn(["pdftoppm", "-f", "1", "-l", "1", "-scale-to", "1200", "-png", "-"],
            { stdin: file.fd, stdout: "pipe", stderr: "ignore", timeout: 4000 });
        const image = await new Response(converter.stdout).bytes();
        if (await converter.exited === 0 && image.length) process.stdout.write("data:image/png;base64," + Buffer.from(image).toString("base64"));
    } else {
        const buffer = Buffer.alloc(65536);
        const { bytesRead } = await file.read(buffer);
        const text = buffer.subarray(0, bytesRead);
        if (!text.includes(0)) process.stdout.write(text);
    }
} finally {
    await file.close();
}
