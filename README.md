# EduKongo

Portail de gestion scolaire pour les directeurs et le personnel. L’interface propose un lanceur adapté aux téléphones, des fenêtres par rubrique et une recherche des outils disponibles selon le rôle.

## Développement

Node.js 22.12 ou plus récent est nécessaire.

```sh
npm install
npm run build
npm run preview
```

La compilation extrait les styles et le code de `index.html`, puis Vite produit les fichiers optimisés dans `dist`. Le fichier HTML à la racine reste également utilisable directement avec `supabase-config.js`.

## Cloudflare Workers

Le fichier `wrangler.jsonc` publie uniquement `dist` comme ressources statiques. Dans **Workers & Pages → edukongo → Settings → Build**, configurer la branche `main`, la commande de build `npm run build` et la commande de déploiement `npx wrangler deploy`. Le nom du Worker est `edukongo`.

En local, après authentification Wrangler, `npm run deploy` compile et publie le Worker.

## Supabase

1. Créer un projet et activer l’authentification par e-mail.
2. Exécuter `EduKongo-Supabase.sql`, `EduKongo-Equipe.sql`, puis `EduKongo-Inscriptions.sql` dans SQL Editor.
3. Renseigner Project URL et la clé Publishable dans `supabase-config.js`. Ne jamais y placer une clé secrète ou service_role.
4. Créer et confirmer le compte administrateur EduKongo, puis l’ajouter à `edukongo_platform_admins` selon le commentaire du troisième script.
5. Renseigner l’adresse publique du site dans **Authentication → URL Configuration → Site URL**.
6. Le directeur envoie sa demande depuis **Inscrire une école en ligne**. L’administrateur la valide dans **Administration EduKongo**. Après validation, le directeur choisit **Ouvrir une école existante**.

Le tableau de bord indique les modifications locales en attente et la date du dernier échange enregistré. En cas de modification concurrente du même élément, la synchronisation demande quelle version conserver. La copie locale avant conflit est exportable depuis **Sauvegarde**.

La synchronisation reste manuelle. Les accès serveur couvrent les classes d’une école selon le rôle. Les copies locales restent sur les appareils après retrait d’un accès. Avant toute utilisation réelle, vérifier les règles d’accès avec des comptes de chaque rôle et protéger les appareils.

Voir `Guide-EduKongo.md` pour le parcours du personnel.

## Vérification de la fusion

`npm test` vérifie les scénarios de fusion et de conflit avec des données fictives. La compilation lance ces vérifications avant Vite.
