import { mkdtemp, readFile, writeFile, rm, cp } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve, join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { build } from "vite";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const stage = await mkdtemp(join(tmpdir(), "edukongo-vite-"));
try {
  const source = await readFile(join(root, "index.html"), "utf8");
  const config = await readFile(join(root, "supabase-config.js"), "utf8");
  const styles = source.match(/<style>([\s\S]*?)<\/style>/);
  const app = source.match(/<script>\s*([\s\S]*?)<\/script>/);
  if (!styles || !app || !source.includes('<script src="supabase-config.js"></script>')) {
    throw new Error("Les éléments nécessaires à la compilation sont absents.");
  }
  const html = source
    .replace(styles[0], '<link rel="stylesheet" href="./styles.css">')
    .replace('<script src="supabase-config.js"></script>', "")
    .replace(app[0], '<script type="module" src="./app.js"></script>');
  await Promise.all([
    writeFile(join(stage, "index.html"), html),
    writeFile(join(stage, "styles.css"), styles[1]),
    writeFile(join(stage, "supabase-config.js"), config),
    writeFile(join(stage, "app.js"), 'import "./supabase-config.js";\n' + app[1])
  ]);
  await build({
    configFile: false,
    root: stage,
    publicDir: false,
    base: "/",
    build: { outDir: join(root, "dist"), emptyOutDir: true, target: "es2022" }
  });
  await writeFile(join(root, "dist", "sw.js"), await readFile(join(root, "sw.js"), "utf8"));
  // Fichiers de l’application installable (manifeste et icônes).
  await cp(join(root, "manifest.webmanifest"), join(root, "dist", "manifest.webmanifest"));
  await cp(join(root, "icons"), join(root, "dist", "icons"), { recursive: true });
} finally {
  await rm(stage, { recursive: true, force: true });
}
