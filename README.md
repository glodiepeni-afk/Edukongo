# EduKongo

Application de gestion scolaire avec espaces par école et fenêtres par rôle.

## Démarrage local

Ouvrir `index.html` dans un navigateur. Les données locales sont conservées dans le stockage du navigateur. Pour le partage entre appareils, configurez Supabase.

## Configuration Supabase

1. Créer un projet Supabase et activer l’authentification par e-mail.
2. Dans le SQL Editor, exécuter `EduKongo-Supabase.sql`, puis `EduKongo-Equipe.sql`.
3. Dans les paramètres API du projet, récupérer Project URL et la clé Publishable (ou l’ancienne clé anon).
4. Renseigner une seule fois `supabase-config.js` avec ces deux valeurs publiques et déployer les fichiers ensemble. Ne jamais y placer une clé secrète ou service_role.
5. Créer les écoles et associer les comptes directeurs selon les commentaires du premier script SQL.
6. Le directeur synchronise son école, puis attribue les rôles des comptes confirmés depuis **Personnel en ligne**.

Quand la configuration centrale est renseignée, la connexion du personnel demande seulement l’e-mail et le mot de passe. Le rôle et l’école proviennent du serveur. Le personnel peut créer un compte depuis cet écran si les inscriptions sont activées.

## Données et limites

La synchronisation est manuelle. Les autorisations serveur sont définies dans les scripts SQL. Les rôles du personnel couvrent les classes de leur école. Les copies locales restent sur l’appareil après retrait d’un accès en ligne. Protégez les appareils et sauvegardez les données. Une mise en production nécessite une vérification des politiques d’accès et des essais avec des comptes de chaque rôle.

Voir `Guide-EduKongo.md` pour le parcours des appareils.
