// Renders post1.html frame by frame and encodes post1.mp4 (LinkedIn video) and post1.gif.
// Usage: node render.mjs <frames-dir> [fps]   — needs playwright + ffmpeg.
import { createRequire } from "node:module";
import { execFileSync } from "node:child_process";
import { mkdirSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
// CommonJS require honors NODE_PATH, so a globally installed playwright also works.
const { chromium } = createRequire(import.meta.url)("playwright");
const framesDir = process.argv[2];
const fps = Number(process.argv[3] ?? 24);
if (!framesDir) throw new Error("usage: node render.mjs <frames-dir> [fps]; got no frames-dir");

rmSync(framesDir, { recursive: true, force: true });
mkdirSync(framesDir, { recursive: true });

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1080, height: 1080 }, deviceScaleFactor: 1 });
await page.goto("file://" + join(here, "post1.html"));
await page.evaluate(() => document.fonts.ready);
const duration = await page.evaluate(() => window.DURATION);
const total = Math.round(duration * fps);

for (let i = 0; i < total; i++) {
  await page.evaluate((t) => window.render(t), i / fps);
  await page.screenshot({ path: join(framesDir, `f${String(i).padStart(4, "0")}.png`) });
}
await browser.close();

const input = ["-framerate", String(fps), "-i", join(framesDir, "f%04d.png")];
execFileSync("ffmpeg", ["-y", "-loglevel", "error", ...input,
  "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", join(here, "post1.mp4")]);
execFileSync("ffmpeg", ["-y", "-loglevel", "error", ...input, "-vf",
  "fps=12,scale=720:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=none",
  "-loop", "0", join(here, "post1.gif")]);
console.log(`rendered ${total} frames → post1.mp4, post1.gif`);
