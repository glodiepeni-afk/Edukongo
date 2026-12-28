import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const html=readFileSync(new URL("../index.html",import.meta.url),"utf8");

test("le document conserve une seule racine de navigation",()=>{
  assert.match(html,/<main>[\s\S]*?<div id="home"><\/div>[\s\S]*?<section id="win" class="workspace-page"[^>]*hidden>/);
  assert.equal((html.match(/id="home"/g)||[]).length,1);
  assert.equal((html.match(/id="win"/g)||[]).length,1);
});
test("les identifiants HTML sont uniques",()=>{
  const ids=[...html.matchAll(/\bid=["']([^"']+)["']/g)].map(m=>m[1]);
  assert.deepEqual([...new Set(ids.filter((id,i)=>ids.indexOf(id)!==i))],[]);
});
test("un seul écran est interactif à la fois",()=>{
  const css=html.slice(html.lastIndexOf('<style id="edukongo-stable-layout-contract-2026">'));
  assert.match(css,/body\.workspace-open>main>#home\{display:none!important/);
  assert.match(css,/body\.workspace-open>main>#win\.workspace-page:not\(\[hidden\]\)\{[^}]*position:fixed!important;inset:0!important/);
  assert.match(css,/body:not\(\.workspace-open\)>main>#win\{display:none!important/);
  assert.match(css,/#win\[hidden\]\{display:none!important/);
});
test("les pages sont adaptées aux petits écrans et au mouvement réduit",()=>{
  const css=html.slice(html.lastIndexOf('<style id="edukongo-stable-layout-contract-2026">'));
  assert.match(css,/@media\(max-width:650px\)/);
  assert.match(css,/@media\(prefers-reduced-motion:reduce\)/);
});

test("le calendrier scolaire est configurable sans supprimer les anciennes périodes",()=>{
  assert.ok(html.includes('const termSelect=()=>select(termOptions())'));
  assert.ok(html.includes('term=select(termOptions(true))'));
  assert.ok(html.includes('periodType:"Trimestre"'));
  assert.ok(html.includes('academicConfig:{country:country.value.trim()'));
  assert.ok(html.includes('const academicYear=()=>'));
});
test("les classes africaines peuvent inclure groupes, séries et options",()=>{
  assert.ok(html.includes('group=input({maxLength:30'));
  assert.ok(html.includes('className=[cls.value.trim(),group.value.trim()].filter(Boolean).join(" ")'));
  assert.ok(html.includes('db.subjects?.[baseClassLevel(c)]'));
  assert.ok(html.includes('LEVELS.indexOf(baseClassLevel(a))'));
  assert.ok(html.includes(String.raw`split(/\s+/)[0]`));
});

test("la navigation mobile est compacte, fermée par défaut et se referme après ouverture d’un module",()=>{
  const mobile=html.slice(html.indexOf('<style id="edukongo-mobile-workspace-navigation-2026-12-28">'));
  assert.match(mobile,/@media \(max-width:850px\)/);
  assert.match(mobile,/#nav:not\(\[hidden\]\)/);
  assert.match(mobile,/max-height:calc\(100dvh/);
  assert.match(mobile,/min-height:48px/);
  assert.match(mobile,/grid-template-columns:minmax\(0,1fr\)/);
  assert.match(html,/renderSidebar\(role\);\s*if\(window\.matchMedia\?\.\("\(max-width:850px\)"\)\.matches\)\{nav\.hidden=true/);
  assert.match(html,/function renderWorkspace\(name\)[\s\S]*?nav\.hidden=true/);
});
test("les formulaires et tableaux restent utilisables sur petit écran sans agrandir la page",()=>{
  const mobile=html.slice(html.indexOf('<style id="edukongo-mobile-workspace-navigation-2026-12-28">'));
  assert.match(mobile,/input,select,textarea\{width:100%;min-width:0;min-height:48px;font-size:16px\}/);
  assert.match(mobile,/\.wrap\{max-width:100%;overflow-x:auto/);
  assert.match(mobile,/table\{min-width:560px\}/);
  assert.match(mobile,/@media\(prefers-reduced-motion:reduce\)/);
});

test("le formulaire d’assistance prépare un message et demande le consentement",()=>{
  assert.match(html,/\["assistance","Assistance"/);
  assert.match(html,/Nom et prénom/);
  assert.match(html,/Description détaillée/);
  assert.match(html,/Étapes pour reproduire/);
  assert.match(html,/Photo ou capture d’écran/);
  assert.match(html,/J’accepte de transmettre les coordonnées/);
  assert.match(html,/wa\.me\/242065060611/);
  assert.match(html,/mailto:glodiepeni@gmail\.com/);
  assert.match(html,/N’indiquez jamais de mot de passe/);
});
test("le formulaire explique la limite de transmission des captures",()=>{
  assert.match(html,/joignez la capture avant l’envoi/);
  assert.match(html,/Ajoutez la capture en pièce jointe avant l’envoi/);
});

test("la page Entreprise présente le logo et les informations validées",()=>{
  assert.match(html,/assets\/brand\/francis-glodi-compagnie\.webp/);
  assert.match(html,/Logo de Francis Glodi compagnie/);
  assert.match(html,/Francis Glodi compagnie/);
  assert.match(html,/créée le 28 novembre 2026/);
  assert.match(html,/Francis Cherel Glodi/);
  assert.match(html,/33 rue des Chants, quartier Nkombo, Brazzaville, République du Congo/);
  assert.match(html,/wa\.me\/242065060611/);
  assert.match(html,/mailto:glodiepeni@gmail\.com/);
});
test("le logo de l’entreprise reste absent de l’écran de démarrage",()=>{
  const intro=html.match(/<div id="app-intro"[\s\S]*?<\/div>/)?.[0]||"";
  assert.doesNotMatch(intro,/francis-glodi-compagnie\.webp/);
});

test("la page Entreprise et les mentions À propos sont actualisées",()=>{
  assert.match(html,/Version 1\.1 · Mise à jour : 28 décembre 2026/);
  assert.match(html,/créée le 28 novembre 2026/);
  assert.match(html,/Les informations d’immatriculation et le statut juridique ne sont pas renseignés/);
  assert.match(html,/Comment contacter l’assistance EduKongo/);
  assert.match(html,/Les captures d’écran sont-elles envoyées automatiquement/);
});

test("la navigation utilise des cartes lisibles sans modifier les fonctions ni les fonds principaux",()=>{
  const css=html.slice(html.indexOf('<style id="edukongo-card-first-navigation-2026-12-28">'));
  assert.match(css,/#nav \.sidebar-group-links a\{[^}]*border:1px solid/);
  assert.match(css,/#nav \.sidebar-group-links a\{[^}]*min-height:48px/);
  assert.match(css,/:focus-visible\{outline:3px solid/);
  assert.match(css,/#nav \.sidebar-group-links a\[aria-current=page\]/);
  assert.match(css,/#nav\[hidden\]\{display:none!important\}/);
  assert.ok(html.lastIndexOf('<style id="edukongo-card-first-navigation-2026-12-28">')>html.lastIndexOf('</script>'));
  assert.match(css,/@media\(max-width:850px\)/);
  assert.match(css,/@media\(max-width:420px\)/);
  assert.match(css,/html\.dark-theme #nav/);
  assert.match(css,/prefers-reduced-motion:reduce/);
  assert.match(html,/function renderSidebar\(accountRole\)/);
  assert.match(html,/function renderWorkspace\(name\)/);
  assert.match(html,/\.launch-hero\{display:grid/);
});

test("les raccourcis de modules sont accessibles au clavier et les tableaux de données restent des tableaux",()=>{
  const css=html.slice(html.indexOf('<style id="edukongo-card-first-navigation-2026-12-28">'));
  assert.match(css,/#win \.module-content :is\(\.cards>\*,\.tiles button,\.workspace-launch-card\):focus-visible\{outline:3px solid/);
  assert.match(css,/@media\(prefers-reduced-motion:reduce\)/);
  assert.match(html,/table\{min-width:560px\}/);
  assert.doesNotMatch(css,/table\s*\{\s*display\s*:\s*grid/);
});

test("le formulaire d’assistance valide les champs requis et l’e-mail facultatif",()=>{
  assert.match(html,/for\(const el of \[name,school,phone,category,description,steps\]\)\{el\.required=true;el\.setAttribute\("aria-required","true"\)\}/);
  assert.match(html,/type\.required=true;type\.setAttribute\("aria-required","true"\)/);
  assert.match(html,/check\.required=true;check\.setAttribute\("aria-required","true"\)/);
  assert.match(html,/if\(mail\.value\.trim\(\)&&!mail\.validity\.valid\)/);
  assert.match(html,/mail\.focus\(\)/);
});

test("l’accueil avant connexion présente les six accès en cartes individuelles",()=>{
  const start=html.indexOf("function renderLauncher(){");
  const launcher=html.slice(start,html.indexOf("\nfunction login(",start));
  assert.match(launcher,/className:"launch-grid launch-home-grid"/);
  assert.match(launcher,/\.\.\.choices\.map\(makeCard\)/);
  for(const label of ["Connexion directeur","Connexion du personnel","Inscrire une école en ligne","Ouvrir une école existante","Espace Élève \/ Parent","Administration EduKongo"]) assert.ok(launcher.includes(label),label);
  assert.doesNotMatch(launcher,/className:"launch-group"|className:"launch-groups"|<details/);
});

test("le portail d’accueil conserve le fond photographique et affiche les accès individuellement",()=>{
  assert.match(html,/body\{font-family:Inter,[^}]*background:[^;]*https:\/\/www\.snpc-group\.com\/photo\/art\/grande\/92614331-64890171\.jpg/);
  assert.match(html,/\.launch-access-compact/);
  assert.match(html,/\.launch-grid\{/);
  assert.match(html,/function renderLauncher\(\)/);
  for(const label of ["Connexion directeur","Connexion du personnel","Inscrire une école en ligne","Ouvrir une école existante","Espace Élève \/ Parent","Administration EduKongo"]) assert.ok(html.includes(label),label);
  assert.doesNotMatch(html,/className:"launch-group"|className:"launch-groups"/);
});


test("les icônes de navigation et de modules utilisent des emoji professionnels cohérents",()=>{
  assert.match(html,/<style id="edukongo-professional-emoji-2026">/);
  assert.match(html,/\.ui-icon\{[^}]*font-family:"Apple Color Emoji","Segoe UI Emoji","Noto Color Emoji"/);
  assert.match(html,/\.ui-icon svg\{display:none!important\}/);
  const start=html.indexOf("const icon=n=>{");
  const end=html.indexOf("\nconst iconBtn=",start);
  assert.ok(start>=0&&end>start,"fonction centrale icon() présente");
  const source=html.slice(start,end);
  assert.match(source,/normalize\("NFD"\)/);
  for(const emoji of ["🏠","🏫","🎓","📚","🗓️","📝","📑","💳","💼","🔄","💾","🔐","⚙️","🛟","🚪","🏛️","📅","🚨","🔎","🔔","👩‍🏫","💬","📊","🖨️"]) assert.ok(source.includes(emoji),emoji);
  assert.match(source,/rules\.find\(\(\[pattern\]\)=>pattern\.test\(label\)\)/);
  assert.match(source,/className="ui-icon"/);
  assert.match(html,/const iconBtn=\(n,action\)=>\{const b=btn\("",action\)/);
  assert.match(html,/const navLink=\(n,href\)=>\{const a=\$\("a",\{href\}\);a\.append\(icon\(n\)/);
});


test("les icônes statiques de l’en-tête suivent aussi le langage emoji",()=>{
  assert.ok(html.includes('<span class="ui-icon" aria-hidden="true">☰</span><span>Menu</span>'));
  assert.ok(html.includes('<span class="ui-icon" aria-hidden="true">ℹ️</span><span>À propos</span>'));
  assert.doesNotMatch(html,/<svg class="ui-icon"/);
  assert.match(html,/<svg class="school-logo"/);
});


test("le logo FG apparaît en miniature à côté de la signature sur le deuxième écran animé uniquement",()=>{
  const start=html.indexOf('const logo=document.querySelector("header .school-logo")');
  const end=html.indexOf('})();',start);
  assert.ok(start>=0&&end>start,"initialisation des deux écrans d’animation présente");
  const splash=html.slice(start,end);
  const first=splash.slice(splash.indexOf('const first='),splash.indexOf('const second='));
  const second=splash.slice(splash.indexOf('const second='),splash.indexOf('const showAnnouncements='));
  assert.doesNotMatch(first,/companyLogo|by Francis Glodi Compagnie/);
  assert.ok(!first.includes("francis-glodi-compagnie.webp"));
  assert.ok(second.includes('className="splash-byline-row"'));
  assert.ok(second.includes('className="splash-company-logo"'));
  assert.ok(second.includes('assets/brand/francis-glodi-compagnie.webp'));
  assert.ok(second.includes('byline.textContent="by Francis Glodi Compagnie"'));
  assert.ok(second.includes("bylineRow.append(companyLogo,byline)"));
  assert.ok(second.includes("copy.append(secondLogo,title,bylineRow,motto,announcement)"));
  assert.ok(html.includes("#edukongo-splash .splash-byline-row{display:flex;align-items:center"));
  assert.ok(html.includes("#edukongo-splash .splash-company-logo{display:block"));
  assert.ok(html.includes("@media(max-width:600px){#edukongo-splash .splash-byline-row"));
});


test("le build copie les ressources de marque utilisées par l’application dans dist",()=>{
  const buildScript=readFileSync(new URL("../scripts/build.mjs",import.meta.url),"utf8");
  assert.match(buildScript,/cp\(join\(root, "assets", "brand"\), join\(root, "dist", "assets", "brand"\), \{ recursive: true \}\)/);
  assert.match(html,/assets\/brand\/francis-glodi-compagnie\.webp/);
});
