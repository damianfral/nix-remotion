import { spawnSync } from "child_process";
import { join } from "path";

const browserExecutable = process.env.CHROME_PATH;

if (!browserExecutable) {
  console.error("CHROME_PATH is not set. Run inside 'nix develop'.");
  process.exit(1);
}

const remotionBin = join(__dirname, "node_modules", ".bin", "remotion");

const args = [
  "render",
  "src/index.tsx",
  "RemotionDemo",
  "out/demo.webm",
  `--browser-executable=${browserExecutable}`,
  "--chrome-mode=headless-shell",
  "--audio-codec=opus",
  "--chrome-flag=--no-sandbox",
  "--chrome-flag=--disable-setuid-sandbox",
  "--chrome-flag=--disable-dev-shm-usage",
  "--chrome-flag=--disable-gpu",
];

const result = spawnSync(remotionBin, args, { stdio: "inherit", shell: false });

if (result.status !== 0) {
  process.exit(result.status ?? 1);
}
