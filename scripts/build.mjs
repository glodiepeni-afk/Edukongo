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

  // Masquer les scripts avant de collecter les styles : certains modèles HTML
  // contenus dans le JavaScript peuvent eux-mêmes contenir une balise <style>.
  const scripts = [];
  const masked = source.replace(/<script\b[\s\S]*?<\/script>/gi, script => {
    const marker = "<!--EDUKONGO_SCRIPT_SLOT_" + scripts.length + "-->";
    scripts.push(script);
    return marker;
  });
  const styleBlocks = [...masked.matchAll(/<style\b[^>]*>([\s\S]*?)<\/style>/gi)];
  if (styleBlocks.length === 0 || scripts.length < 2 ||
      !scripts[0].includes('src="supabase-config.js"') ||
      !scripts[1].startsWith("<script>")) {
    throw new Error("Les styles ou scripts nécessaires à la compilation sont absents.");
  }

  const styles = styleBlocks.map(match => match[1]).join("\n\n");
  let html = masked.replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, "");
  html = html.replace("</head>", '<link rel="stylesheet" href="./styles.css"></head>');
  html = html
    .replace("<!--EDUKONGO_SCRIPT_SLOT_0-->", "")
    .replace("<!--EDUKONGO_SCRIPT_SLOT_1-->", '<script type="module" src="./app.js"></script>');
  for (let i = 2; i < scripts.length; i++) {
    html = html.replace("<!--EDUKONGO_SCRIPT_SLOT_" + i + "-->", scripts[i]);
  }
  // Les styles identifiés sont déjà exportés dans styles.css. Retirer tout bloc
  // EduKongo injecté par erreur dans le script évite les erreurs de syntaxe Vite.
  const appSource = scripts[1].replace(/^<script>/, "").replace(/<\/script>$/, "");
  const cleanAppSource = appSource.replace(/<style\b(?=[^>]*\bid=["']edukongo-)[^>]*>[\s\S]*?<\/style>/gi, "");
  await Promise.all([
    writeFile(join(stage, "index.html"), html),
    writeFile(join(stage, "styles.css"), styles),
    writeFile(join(stage, "supabase-config.js"), config),
    writeFile(join(stage, "app.js"), 'import "./supabase-config.js";\n' + cleanAppSource)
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
  // Ressources de marque utilisées par les écrans et pages de l’application.
  await cp(join(root, "assets", "brand"), join(root, "dist", "assets", "brand"), { recursive: true });
} finally {
  await rm(stage, { recursive: true, force: true });
}
