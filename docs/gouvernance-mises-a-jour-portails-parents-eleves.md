# Gouvernance des mises à jour de la plateforme et espaces parents/élèves

> Spécification de périmètre et de sécurité. Cette PR ne modifie ni le code de l'application, ni les schémas, ni les politiques, ni les comptes, ni la production.

## 1. Trois espaces distincts, un même dossier scolaire fiable

EduKongo doit couvrir trois publics sans mélanger leurs privilèges :

1. **Administration de la plateforme (propriétaire)** : gouvernance globale du service, mises à jour, versions, maintenance, sécurité, établissements, abonnements, assistance et audit.
2. **Parents / tuteurs** : consultation limitée aux enfants effectivement rattachés et autorisés, communication avec l'établissement, suivi et accusés de lecture.
3. **Élèves** : espace personnel limité à leur propre dossier, à leur scolarité et aux services pédagogiques qui leur sont destinés.

Le compte propriétaire de la plateforme reste séparé des comptes d'établissement. Un directeur, proviseur, promoteur ou administrateur d'école ne reçoit jamais les privilèges de propriétaire de la plateforme. Les pages de connexion ordinaires ne révèlent aucune adresse, aucun indice ou fragment d'identifiant du propriétaire.

## 2. Administration de la plateforme — mises à jour et exploitation

L'espace propriétaire doit comporter une rubrique **Versions et mises à jour** avec les fonctions suivantes.

### Registre des versions
Pour chaque version : numéro/version sémantique, canal (interne, test, bêta, stable), date de préparation, date de publication, notes de version, correctifs, évolutions, exigences minimales, compatibilité navigateur/appareil et statut (brouillon, en test, approuvée, publiée, retirée).

### Cycle de publication contrôlé
États recommandés :
- préparation ;
- tests automatiques ;
- recette staging ;
- approbation propriétaire ;
- déploiement progressif ;
- surveillance ;
- généralisation ;
- suspension ou retour arrière.

Aucune mise à jour ne doit être déclarée réussie sur la seule base d'un commit ou d'un déploiement. Conserver les preuves : commit, artefact/build, résultat des contrôles, environnement, approbateur, date, incidents et décision.

### Politique de compatibilité
- Distinguer version disponible, version recommandée et version minimale supportée.
- Prévenir avant toute incompatibilité et expliquer les conséquences.
- Ne jamais forcer une mise à jour qui ferait perdre des données locales non synchronisées.
- Prévoir une sauvegarde et un contrôle de synchronisation avant les changements de stockage.
- Garder une fenêtre de compatibilité pour les clients PWA et les navigateurs mobiles.
- Ne jamais afficher de faux bouton « mise à jour effectuée » si l'appareil doit simplement recharger ou récupérer un nouveau cache.
- Les migrations de données doivent être versionnées, idempotentes, testées en staging et accompagnées d'un retour arrière documenté.

### Communication et exploitation
- Notes de version consultables par le propriétaire et résumé adapté aux directeurs/écoles.
- Annonce de maintenance planifiée, incidents, début/fin d'intervention et état du service.
- Ciblage par canal, établissement ou catégorie d'utilisateur, sans exposer les données d'une école à une autre.
- Historique des annonces, destinataires, lectures et accusés de réception.
- Tableau des versions observées, appareils compatibles, clients obsolètes, erreurs de synchronisation et alertes, seulement lorsque les signaux existent réellement.
- Commandes sensibles (publication, blocage, retour arrière, suspension) protégées par MFA, confirmation explicite, journal d'audit et contrôle serveur.

**Important :** l'espace propriétaire existant et les outils de gestion des établissements ne doivent pas être remplacés. La rubrique mises à jour vient compléter le tableau de bord. Les indicateurs d'appareils, sessions, synchronisation ou paiement doivent être signalés comme indisponibles tant que leur collecte réelle et leur validation ne sont pas opérationnelles.

## 3. Espace parent / tuteur

### Accès et rattachement
- Un parent peut avoir plusieurs enfants, y compris dans des établissements différents, sans fusionner leurs dossiers.
- Un lien parent-élève doit être créé par un processus vérifié : invitation de l'établissement, code à usage limité ou preuve contrôlée.
- Le parent ne peut jamais rechercher librement ni consulter un élève non lié.
- Les liens peuvent être suspendus, révoqués ou corrigés avec motif et audit.
- Un changement d'établissement ne doit pas transférer automatiquement les droits de l'ancien parent ou de l'ancien établissement.
- Prévoir plusieurs responsables autorisés selon les règles de l'établissement et les décisions légales applicables ; ne pas présumer qu'un seul parent est toujours le représentant légal.

### Fonctions
- Profil et identité scolaire de chaque enfant, classe, année scolaire et historique publié.
- Bulletins validés, notes publiées, appréciations et décisions officiellement validées.
- Présences, absences, retards et justificatifs selon les droits accordés.
- Emploi du temps, calendrier, devoirs, travaux, stages et informations pédagogiques publiées.
- Frais, échéances et reçus uniquement si l'établissement active ce service et selon les droits financiers applicables.
- Messages à l'établissement et remarques pédagogiques destinées aux parents.
- Notifications et historique des communications avec accusé de lecture.

Les parents ne modifient jamais les notes, décisions de conseil, présences officielles ou sanctions. Ils peuvent déposer un justificatif ou demander une rectification ; la décision reste à l'établissement.

## 4. Espace élève

### Accès personnel
L'élève ne consulte que son propre dossier et uniquement les informations publiées ou autorisées. Le contrôle d'accès doit utiliser l'identifiant élève stable, l'établissement, le compte lié et l'inscription annuelle active. L'interface ne suffit pas : chaque lecture et chaque action sont contrôlées côté serveur.

### Fonctions
- Tableau de bord personnel : classe, année, emploi du temps et annonces.
- Notes et bulletins publiés, appréciations et historique scolaire autorisé.
- Présences, absences, retards et statut des justificatifs.
- Devoirs, consignes, ressources, travaux à remettre et retours des enseignants.
- Informations de stage, ateliers et compétences pratiques pour les filières techniques/professionnelles lorsque l'établissement les utilise.
- Messagerie pédagogique encadrée et notifications.
- Paramètres du compte et demande d'assistance.

Un élève ne voit jamais les dossiers, notes, sanctions, messages privés ou coordonnées d'autres élèves. Il ne peut pas publier ou modifier lui-même un bulletin ou une décision de passage.

## 5. Notifications, remarques et discipline

Distinguer strictement trois objets :

1. **Remarque pédagogique aux parents** : conseil ou observation d'un enseignant habilité ou de la direction, liée à l'élève, avec date, auteur, destinataire et historique.
2. **Alerte de suivi** : absence, retards, résultats fragiles, travail non remis ou besoin d'accompagnement. Elle doit rester factuelle et ne pas devenir automatiquement une sanction.
3. **Procédure disciplinaire officielle** : avertissement, convocation, proposition de sanction ou d'exclusion et décision finale. Les étapes, pièces, responsables, dates et notifications doivent être conservés. Une proposition d'exclusion n'est pas une décision d'exclusion ; seule l'autorité compétente valide la décision.

Les notifications peuvent être envoyées aux parents et élèves concernés selon le type et la politique de l'établissement. Elles ne doivent pas révéler à un parent les informations d'un autre enfant ou à un élève les messages destinés aux responsables.

## 6. Autorisations et séparation des données

- Propriétaire plateforme : accès global aux fonctions de gouvernance, mais pas de consultation ordinaire des contenus pédagogiques privés sans nécessité autorisée et auditée.
- Direction d'établissement : administration de son établissement selon le mandat et les fonctions autorisées.
- Enseignant : classes, matières et élèves affectés uniquement ; notes et remarques selon délégation.
- Parent : enfants liés et informations explicitement publiées.
- Élève : son propre dossier.
- Les rôles techniques (propriétaire de plateforme, administrateur d'établissement) restent distincts des titres professionnels (directeur, proviseur, directeur des études, censeur, etc.).
- RLS, RPC et contrôles de périmètre doivent bloquer les accès inter-établissements, même en cas d'appel direct ou de client modifié.
- Les exports, notifications, pièces jointes et historiques appliquent les mêmes restrictions que les écrans.
- Toute lecture sensible, modification de lien parent, publication de bulletin ou action administrative est traçable selon une politique de minimisation des données.

## 7. Compatibilité avec l'existant à préserver

L'inventaire en lecture seule a confirmé les tables existantes :
- `edukongo_platform_owners`, `edukongo_platform_admins`, `edukongo_platform_audit`, `edukongo_platform_announcements`, `edukongo_platform_maintenance`, `edukongo_platform_devices`, `edukongo_platform_school_controls` ;
- `edukongo_parent_accounts`, `edukongo_parent_student_links`, `edukongo_student_accounts` ;
- `edukongo_schools`, `edukongo_staff`, `edukongo_staff_classes`.

Les tables parent/enfant et administration de plateforme existent déjà. Leur présence ne prouve pas que toutes les fonctions de portail, de suivi d'appareils ou de publication sont achevées. Toute prochaine étape doit examiner les RPC, grants, RLS, appels frontend et parcours réels avant de créer ou modifier une structure.

Les fonctions d'annonce et de maintenance déjà existantes doivent être réutilisées si leurs contrats et contrôles conviennent. Ne pas créer un second système de notifications, un second registre propriétaire ou des liens parent/enfant parallèles sans démontrer le besoin.

## 8. Tests isolés obligatoires

### Administration et versions
1. Un directeur d'école ne peut ni lire ni appeler les commandes propriétaire.
2. Un compte propriétaire sans MFA validé ne peut pas publier une version ou déclencher un retour arrière.
3. Une version en brouillon ou en test ne s'affiche pas comme stable.
4. Une annonce ciblée à une école n'est visible par aucune autre école.
5. Un client hors ligne avec données non synchronisées reçoit un avertissement et n'est pas forcé à perdre ses données.
6. Une publication incomplète, une migration échouée ou un contrôle rouge bloque la généralisation.
7. L'audit conserve l'acteur, l'action, la version, l'environnement et le résultat.

### Parents
1. Un parent lié à deux enfants voit uniquement ces deux dossiers.
2. Un parent non lié ou révoqué ne peut plus consulter le dossier, même par appel RPC direct.
3. Un parent ne peut modifier ni notes, ni présences officielles, ni décisions.
4. Un justificatif envoyé est visible par les seuls personnels autorisés.
5. Une remarque pédagogique et une procédure disciplinaire restent séparées.
6. Les accusés de lecture sont liés au destinataire réel.

### Élèves
1. Un élève ne peut lire que son propre dossier.
2. Modifier l'identifiant élève dans une requête ne donne aucun accès à un autre compte.
3. Un bulletin non publié ou une décision non validée reste inaccessible.
4. Un élève ne peut modifier aucune note, présence ou décision officielle.
5. Le changement d'année conserve l'historique sans exposer les données d'un autre établissement.

Tous les tests d'intégration s'exécutent sur une base PostgreSQL jetable et des comptes de test fictifs. Aucun test destructif n'utilise les données de production.

## 9. Ordre d'implémentation

1. Cartographier les écrans, RPC, RLS, grants et fonctions existantes pour les trois espaces.
2. Finaliser les tests d'accès parent/enfant et élève/dossier, puis corriger les lacunes confirmées.
3. Rendre les notifications, remarques et accusés de lecture cohérents et auditables.
4. Construire le registre de versions et les états de publication dans l'espace propriétaire, en réutilisant les tables existantes.
5. Tester la compatibilité PWA, la synchronisation hors ligne et le retour arrière sur staging.
6. Effectuer une recette réelle sur navigateur desktop et mobile avant toute mise en production.

## 10. Portée de cette PR

Cette PR est une spécification documentaire. Elle ne modifie aucune table, aucun rôle, aucune politique RLS, aucune RPC, aucun compte, aucune donnée et aucun déploiement. Elle sert de référence pour l'audit et les développements séparés à venir.
