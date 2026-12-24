# EduKongo

Portail de gestion scolaire pour les écoles de la République du Congo. Les rubriques s’ouvrent en espaces dédiés, avec une navigation claire, des retours après enregistrement et un bulletin prêt à imprimer.

## Fonctionnalités

- Dossiers d’élèves triés par classe et par ordre alphabétique, avec recherche et filtre par classe.
- Présences, incidents, observations pédagogiques et alertes lorsque les absences d’un élève dépassent dix dans un mois.
- Notes, bulletins structurés, frais et reçus imprimables.
- Calendrier scolaire, jours fériés de la République du Congo, devoirs, compositions et examens.
- Soumission des sujets par les enseignants et validation par la direction.
- Personnalisation du nom, du logo, du slogan, de la devise, des coordonnées et de la couleur de l’école.
- Accès par rôles pour les membres du staff et espaces séparés pour les écoles.
- Image d’ambiance et photo d’accueil d’élèves en uniforme.

## Sécurité des données

Les données conservées sur l’appareil sont chiffrées avec AES-GCM. Le code local de l’école dérive une clé avec PBKDF2; la clé déverrouillée reste en mémoire de session. Les mots de passe locaux sont enregistrés sous forme de dérivés PBKDF2. La connexion Supabase utilise HTTPS et les fonctions SQL limitent les accès selon l’école et le rôle.

À chaque ouverture sans session, l’application vide les données privées de sa mémoire et n’affiche aucun dossier sur l’accueil ou la connexion. Le code de l’école est requis pour les déverrouiller. Le chiffrement local ne transforme pas les données Supabase en chiffrement de bout en bout : les données en ligne restent protégées par l’authentification, les fonctions SQL et les règles d’accès du projet. Ne jamais placer une clé secrète ou `service_role` dans le navigateur ou dans ce dépôt.

## Développement

Node.js 22.12 ou plus récent est nécessaire.

```sh
npm install
npm run build
npm run preview
```

La compilation extrait les styles et le code de `index.html`, puis Vite produit les fichiers optimisés dans `dist`. Le fichier HTML à la racine reste également utilisable directement avec `supabase-config.js`.

## Cloudflare Workers

Le fichier `wrangler.jsonc` publie uniquement `dist`. Dans **Workers & Pages → edukongo → Settings → Build**, configurer la branche `main`, la commande de build `npm run build` et la commande de déploiement `npx wrangler deploy`. Le nom du Worker est `edukongo`.

En local, après authentification Wrangler, `npm run deploy` compile et publie le Worker. Les commits sur `main` déclenchent le déploiement configuré dans Cloudflare.

## Supabase

1. Créer un projet et activer l’authentification par e-mail.
2. Exécuter dans SQL Editor : `EduKongo-Supabase.sql`, `EduKongo-Equipe.sql`, `EduKongo-Inscriptions.sql`, puis `EduKongo-Admin-Discipline.sql`.
3. Exécuter ensuite `EduKongo-Calendrier-Enseignants.sql` pour activer les sujets d’évaluation envoyés par les enseignants et leur validation par le directeur.
4. Renseigner Project URL et la clé Publishable dans `supabase-config.js`. N’y placer aucune clé secrète ou `service_role`.
5. Créer et confirmer le compte administrateur EduKongo, puis l’ajouter à `edukongo_platform_admins` selon le commentaire du script d’administration.
6. Renseigner l’adresse publique du site dans **Authentication → URL Configuration → Site URL**.
7. Le directeur choisit **Inscrire une école en ligne**, crée son compte Supabase, confirme son e-mail si demandé, se connecte puis envoie sa demande. L’administrateur EduKongo examine et valide la demande; le directeur ouvre ensuite l’école autorisée. **Créer sur cet appareil (hors ligne)** sert uniquement à un usage local et n’envoie aucune demande.
8. Pour inviter le personnel depuis l’application, déployer une fois la fonction Edge `edukongo-invite-staff` du dossier `supabase/functions/edukongo-invite-staff`. Avec la CLI : `supabase login`, `supabase link --project-ref ID_DU_PROJET`, puis `supabase functions deploy edukongo-invite-staff`.
9. La fonction d’invitation vérifie le JWT et l’appartenance du directeur à l’école. Elle utilise la clé de service uniquement dans l’environnement serveur Supabase. Configurer l’envoi d’e-mails Supabase pour que les invitations arrivent au personnel.

Après l’association initiale et la connexion au serveur, chaque enregistrement est envoyé automatiquement pendant la session. Hors connexion, les modifications restent chiffrées sur l’appareil et repartent au retour du réseau. Le tableau de bord affiche l’état local et la date du dernier échange. En cas de conflit, l’application conserve les données sur l’appareil et demande de résoudre le conflit depuis Synchronisation. Les copies locales restent sur les appareils après le retrait d’un accès; verrouillez ou effacez les appareils partagés.

Voir `Guide-EduKongo.md` pour le parcours du personnel.

