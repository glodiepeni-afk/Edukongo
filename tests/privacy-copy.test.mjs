import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");

test("aucune adresse e-mail privée ou de compte n'est intégrée à l'interface", () => {
  assert.doesNotMatch(html, /[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}/);
  assert.doesNotMatch(html, /const\s+ownerEmail\s*=/);
  assert.doesNotMatch(html, /ownerEmail\s*\+/);
});

test("les coordonnées privées du propriétaire ne sont pas publiées dans l'application", () => {
  assert.doesNotMatch(html, /33 rue des chants Nkombo/i);
  assert.doesNotMatch(html, /mailto:/i);
});

test("les écrans destinés aux utilisateurs ne présentent pas le compte du directeur comme un compte Supabase", () => {
  assert.doesNotMatch(html, /mot de passe Supabase du directeur/i);
  assert.doesNotMatch(html, /projet Supabase, les données de l’école/i);
  assert.doesNotMatch(html, /E-mail Supabase|Mot de passe Supabase|Exécutez [^"\\n]* dans Supabase/i);
  assert.doesNotMatch(html, /Connexion sécurisée à Supabase|Configuration Supabase manquante/i);
});
