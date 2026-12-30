# Audit technique — affectations pédagogiques et synchronisation

Date de l'audit : 29 décembre 2026  
Branche de référence : `feature/document-template-ui-2026-12-29` (PR #34)  
Portée : lecture statique des scripts SQL versionnés et de `index.html`. Aucun accès ni test de données réelles n'est revendiqué.

## 1. Constat confirmé : autorisations enseignant trop larges

Dans `EduKongo-Equipe.sql` :
- `edukongo_staff_read` vérifie l'appartenance à l'établissement et le rôle, puis renvoie à l'enseignant l'ensemble des élèves, notes, matières et enseignants de l'école.
- `edukongo_staff_write` autorise le rôle Enseignant à soumettre les collections entières `grades`, `attendance`, `subjectAttendance` et `subjects`. Le contrôle de version protège contre certains écrasements concurrents, mais ne limite pas les lignes aux classes et matières confiées.
- `edukongo_staff` ne contient que le rôle. Une table séparée `edukongo_staff_classes` existe dans la base, mais son état et son utilisation sont précisés à la section 13 ; elle ne porte pas de matière.

Dans `EduKongo-Calendrier-Enseignants.sql`, les fonctions `edukongo_staff_read` et `edukongo_staff_write` sont redéfinies. Cette version ajoute des règles pour les événements/sujets d'examen, mais conserve la lecture complète des élèves et des collections pédagogiques et l'écriture de collections entières. L'ordre d'exécution de ces deux scripts change donc le corps actif de RPC portant le même nom ; il ne constitue pas une sécurisation des notes par affectation.

L'interface identifie les enseignants par un rôle et des libellés de professeur. Les libellés de `db.teachers` ne sont pas des identités d'autorisation. Masquer une rubrique ou un bouton dans le navigateur ne corrige pas le contrôle serveur.

## 2. Conception cible — affectations individuelles

Réutiliser la table de classes existante `edukongo_staff_classes(school_id,user_id,cls)` après avoir vérifié son historique et ses contraintes. Elle représente une affectation de classe, pas encore une affectation de matière.

Pour les matières, ajouter une relation enfant (nom proposé : `edukongo_staff_subjects`) liée par clé étrangère à `edukongo_staff_classes(school_id,user_id,cls)`, avec :
- `school_id` : établissement ;
- `user_id` : UUID Supabase Auth du membre du personnel ;
- `cls` : classe déjà attribuée ;
- `subject` : matière telle qu'identifiée dans le programme de l'établissement.

Contraintes attendues :
- clé primaire ou unicité sur `(school_id,user_id,cls,subject)` ;
- clé étrangère composite vers l'affectation de classe, avec suppression en cascade ;
- index commençant par `school_id,user_id` ;
- validation côté RPC que la classe existe dans les élèves/programmes de l'école et que la matière figure réellement dans `data->'subjects'->cls` ;
- aucun droit direct d'écriture pour les enseignants ; gestion par RPC réservée au Directeur ;
- aucune attribution automatique à partir d'un nom de professeur, d'un rôle générique, d'un JWT `user_metadata` ou d'une valeur envoyée par le navigateur.

Une classe attribuée sans matière peut servir à un rôle de surveillance ou à des fonctions de présence explicitement autorisées, mais ne doit pas ouvrir la saisie de notes d'enseignant.

Le Directeur gère les affectations. Les enseignants ne peuvent ni créer, ni modifier, ni réactiver leurs propres affectations. Une révocation doit prendre effet à la prochaine requête serveur, sans attendre une mise à jour de l'interface.

## 3. Contrat serveur à implémenter avant activation

Ne pas conserver une RPC générique qui accepte le remplacement des tableaux de notes complets.

1. Lecture : le serveur dérive l'utilisateur depuis `auth.uid()`, vérifie son appartenance à l'établissement et renvoie uniquement les élèves des classes attribuées, les notes des matières attribuées dans ces classes et les données minimales nécessaires à l'interface.
2. Écriture : préférer des RPC ciblées par opération (création/mise à jour d'une note, présence, etc.) ou une fonction de patch qui valide chaque élément. Pour chaque ligne, le serveur vérifie établissement, classe, matière, affectation active, identité et droits sur l'enregistrement existant.
3. Refuser les suppressions ou changements de clé qui déplaceraient une note hors du périmètre attribué. Les écritures doivent être transactionnelles et protéger les mises à jour concurrentes.
4. Ne pas faire confiance aux champs `teacher`, `submittedBy`, `role`, `class` ou `subject` transmis par le client comme preuve d'autorisation.
5. Limiter explicitement `EXECUTE` des fonctions, fixer `search_path`, examiner les fonctions `SECURITY DEFINER` et leurs privilèges. Ne pas exposer une fonction privilégiée à `anon`/PUBLIC.
6. Éviter de renvoyer des données complètes dans la réponse d'une RPC d'écriture : renvoyer le résultat autorisé et la version de synchronisation nécessaires.

## 4. Plan de tests de sécurité requis

Préparer des tests SQL/API exécutés sur un projet de test isolé, avec deux établissements, deux enseignants, plusieurs classes et matières :
- l'enseignant A lit uniquement les classes/matières qui lui sont affectées ;
- l'enseignant B ne lit ni ne modifie les données de A ;
- une tentative d'écriture avec un autre `school_id`, une autre classe ou matière est refusée ;
- la falsification d'un identifiant de professeur, d'un champ de rôle ou d'un `submittedBy` n'accorde aucun droit ;
- la suppression et le déplacement d'une note hors périmètre sont refusés ;
- la révocation bloque immédiatement les lectures et écritures ultérieures ;
- le Directeur peut attribuer et révoquer, mais un enseignant ne peut pas le faire ;
- les rôles Surveillant, Secrétaire et Caissier conservent leurs périmètres métier distincts ;
- les anciennes données sans identifiant de classe/matière stable restent intactes et ne sont pas réaffectées automatiquement.

## 5. Audit de synchronisation multi-appareils — ce qui est établi

Le code de synchronisation de l'espace Directeur :
- lit `edukongo_schools.data` et `version`, calcule une fusion à trois voies à partir d'une base locale, puis écrit le document JSONB complet avec un contrôle de version ;
- `flat/unflat` inclut `subjects`, `teachers` et `schoolProfile`. La configuration des modèles `schoolProfile.documentTemplates` est donc transportée dans le champ `schoolProfile` ;
- les matières sont aplaties par classe ; les notes par élève/période/matière ; les paiements par identifiant ou clé de secours ;
- un conflit simultané sur une même clé déclenche un choix local/serveur dans la synchronisation manuelle. `schoolProfile` est traité comme une valeur globale atomique : deux changements indépendants à l'intérieur du profil peuvent donc demander une résolution manuelle ;
- le flux personnel utilise des RPC `edukongo_staff_read/write` et des champs autorisés selon le rôle, tandis que le flux Directeur utilise une lecture/écriture REST du document JSONB complet.

Les tests unitaires existants couvrent quelques fusions indépendantes, conflits et suppressions. Ils ne prouvent pas qu'une synchronisation réelle entre deux appareils, deux sessions Supabase et un même établissement fonctionne en réseau.

## 6. Risques de synchronisation à traiter

- Le flux Directeur remplace le document JSONB complet : le contrôle `version` évite un écrasement silencieux simple, mais un seul document regroupe encore plusieurs domaines métier.
- La fusion des préférences `schoolProfile` est atomique ; les changements de champs distincts dans le profil peuvent produire un conflit global.
- Le flux personnel ne doit pas être considéré comme sécurisé tant que les RPC larges décrites plus haut restent actives.
- Le code de fusion renumérote les paiements du résultat local ; cette numérotation n'est pas une séquence comptable serveur et ne doit pas être présentée comme une référence transactionnelle.
- Le mécanisme de synchronisation ne valide pas à lui seul les autorisations métier d'une ligne. Les contrôles doivent être faits dans la base avant toute fusion/écriture.
- Les tests statiques et unitaires ne couvrent pas les appareils réels, les pertes réseau, le rafraîchissement de jeton, les révocations en session ni les conflits entre utilisateurs.

## 7. Protocole de validation multi-appareils à exécuter sur un environnement de test

1. Créer une école de test et deux comptes autorisés avec rôles distincts.
2. Connecter un navigateur/ordinateur A et un appareil B avec le même compte Directeur.
3. Modifier séparément un élève sur A et une préférence de modèle dans `schoolProfile.documentTemplates` sur B ; synchroniser dans les deux sens et vérifier que les deux changements subsistent.
4. Modifier la même préférence depuis les deux appareils ; vérifier que le conflit est signalé et qu'aucune version n'est silencieusement perdue.
5. Modifier un programme de matières sur A et une présence sur B ; vérifier la conservation des deux.
6. Répéter avec deux enseignants et confirmer les restrictions côté serveur, y compris après révocation.
7. Simuler une perte réseau, une reconnexion et un jeton expiré ; vérifier que les données locales restent récupérables et que le serveur ne reçoit aucune écriture non autorisée.
8. Exporter/relire les données de test et vérifier l'intégrité des notes, paiements, pièces jointes et paramètres.

## 8. État et interdictions

- Audit statique du dépôt complété par des requêtes SQL en lecture seule sur les métadonnées, les définitions de fonctions et les politiques ; aucune donnée d'élève n'a été lue.
- Aucun SQL de production modifié, aucune migration appliquée, aucune donnée modifiée.
- Aucun test réel multi-appareils effectué.
- Ne pas fusionner ni déployer ce chantier avant migration complète, tests d'accès croisés et vérification des fonctions actives selon l'ordre réel des scripts.
- Les établissements existants, programmes techniques/mixte, notes historiques et paramètres de documents doivent rester inchangés pendant l'introduction des affectations.


## 9. Vérification en lecture seule des métadonnées Supabase

Une interrogation SQL strictement en lecture seule du projet Supabase EduKongo a confirmé :
- `edukongo_schools` contient `id`, `name`, `data jsonb`, `version` et les deux horodatages d'essai ; les données pédagogiques restent regroupées dans le JSONB.
- `edukongo_staff` contient seulement `school_id`, `user_id`, `staff_role` ; aucune colonne d'affectation n'existe.
- `edukongo_school_admins` contient seulement `school_id` et `user_id`.
- Les quatre RPC `edukongo_my_staff`, `edukongo_staff_manage`, `edukongo_staff_read` et `edukongo_staff_write` actuellement présentes sont toutes `SECURITY DEFINER`.
- Les privilèges interrogés indiquent `EXECUTE` refusé à `anon` et accordé à `authenticated` pour ces quatre fonctions. Cela réduit l'accès anonyme, mais ne remplace pas le filtrage métier par affectation.
- La définition active de `edukongo_staff_read/write` inclut le contrôle d'abonnement, puis conserve la lecture complète des élèves et des collections pédagogiques et le patch de collections entières décrit plus haut.

Cette vérification n'a lu aucune donnée d'élève et n'a exécuté aucune instruction de modification. Le schéma JSONB existant et l'absence de tables relationnelles de classes et matières rendent risquée une migration qui inventerait des clés étrangères vers des entités inexistantes. Une table d'affectations de classes existe toutefois déjà ; voir section 13. Les clés matière restent à concevoir et les opérations JSONB doivent être validées sur une branche de test isolée.


## 10. Définition des RPC actives — lecture SQL en lecture seule

La définition actuellement installée dans Supabase a été récupérée avec `pg_get_functiondef` (sans appel de ces RPC et sans modification) :

- `edukongo_staff_read(p_school)` vérifie le rôle dans `edukongo_staff` et l'accès abonnement, puis construit systématiquement `students` avec **tous les élèves** de `edukongo_schools.data`. Les enseignants reçoivent aussi toutes les présences, présences par matière, toutes les notes, tous les programmes et tous les libellés d'enseignants. Les secrétaires reçoivent aussi les élèves et présences; les caissiers reçoivent aussi tous les élèves en plus des paiements.
- `edukongo_staff_write(p_school,p_version,p_patch)` permet à l'enseignant de remplacer les tableaux complets `grades`, `attendance`, `subjectAttendance` et `subjects`. Le contrôle de version est global à l'école; il ne constitue pas une autorisation par élève, classe ou matière.
- `edukongo_staff_manage` vérifie le rôle administrateur de l'école via `edukongo_school_admins`, puis ajoute, modifie ou supprime un membre du personnel. Il ne gère aucune affectation pédagogique.
- `edukongo_my_staff` retourne les établissements et rôles de l'utilisateur authentifié.

La première version du présent audit décrivait déjà le risque enseignant, mais la définition active confirme également que la lecture des élèves est plus large que nécessaire pour plusieurs rôles. Le principe de moindre privilège doit donc s'appliquer à chaque rôle, pas seulement à l'enseignant.

### Précisions de conception après lecture des RPC

Le JSONB est la source métier actuelle :
- les élèves sont identifiés par `students[].id` et leur classe par `students[].cls` ;
- les notes contiennent `sid`, `term` et `subject` ;
- les programmes sont un objet indexé par classe, dont la valeur est une liste de matières ;
- les présences utilisent des dates et des identifiants d'élèves comme clés d'objet.

Il n'existe pas de tables relationnelles de classes ou matières à utiliser comme clés étrangères métier. La table `edukongo_staff_classes` fournit déjà un rattachement classe/utilisateur, mais elle ne gère pas les matières. Les RPC devront vérifier à chaque appel que la classe existe dans les élèves/programmes de l'école et que la matière existe dans le programme de cette classe. Une migration ne doit pas créer de pseudo-FK vers des tables qui n'existent pas.

**Point de compatibilité majeur :** le client actuel envoie des collections complètes via `p_patch`. Il ne faut pas remplacer simplement les RPC par une version filtrée qui écrirait les tableaux reçus : cela pourrait supprimer ou écraser les éléments cachés à l'enseignant. Il faut introduire des RPC de mutation ciblée et adapter le client avant de retirer l'ancien contrat. Pendant la transition, l'ancien accès large doit rester explicitement considéré comme un risque, pas comme une sécurité partielle suffisante.


## 11. Contrat client actuel et incompatibilités constatées

L'interface actuelle confirme le problème de bout en bout :
- à la connexion du personnel, le navigateur appelle `edukongo_staff_read` puis conserve localement le snapshot renvoyé ;
- à la synchronisation, il relit le snapshot complet, fusionne l'ensemble des collections locales et envoie dans `p_patch` les collections complètes permises par `staffWritable` ;
- l'interface « Personnel en ligne » permet au Directeur d'inviter un membre et de lui attribuer un rôle, mais ne présente pas encore de gestion des classes et matières individuelles ;
- la révocation du rôle retire l'accès général, mais il n'existe pas de révocation ciblée d'une affectation pédagogique.

Une incohérence de contrat est également visible : le client peut préparer un patch `events` pour un enseignant, alors que la définition active de `edukongo_staff_write` actuellement installée n'inclut pas `events` dans la liste autorisée. Le message d'erreur du client recommande alors d'exécuter le script calendrier. Il faut harmoniser le schéma SQL effectivement déployé, les scripts versionnés et le client avant d'activer de nouvelles restrictions.

## 12. Déploiement progressif recommandé (sans couper les anciennes écoles)

1. **Inventaire / sauvegarde** : documenter les versions réellement déployées des RPC et conserver une sauvegarde vérifiable des données JSONB de l'environnement de test.
2. **Nouvelles affectations** : ajouter une table d'affectations séparée, sans modifier ni reclasser les données de notes. Les clés classe/matière sont des clés métier textuelles contrôlées contre le JSONB de l'établissement.
3. **Interface Directeur** : ajouter l'attribution et la révocation classe/matière par membre, et afficher explicitement les comptes sans affectation. Ne pas convertir les libellés `db.teachers` en identités Auth.
4. **Nouvelle lecture** : introduire une RPC versionnée de lecture filtrée. Pour un enseignant, elle retourne seulement les classes et matières attribuées et les identifiants d'élèves nécessaires. Pour les autres rôles, appliquer aussi le moindre privilège.
5. **Nouvelle écriture ciblée** : introduire des opérations transactionnelles par note/présence, avec contrôle `auth.uid()`, `school_id`, élève, classe, matière, affectation active et version de l'enregistrement. Refuser explicitement les changements de clé hors périmètre.
6. **Adaptation client** : faire évoluer le client pour consommer les nouvelles RPC et synchroniser des changements ciblés, sans remplacer les collections complètes. Ajouter des tests d'intégration avec deux enseignants et deux appareils.
7. **Transition** : activer d'abord dans une école de test. Les anciens comptes sans affectation restent en lecture/écriture limitée ou passent en mode non autorisé pour les notes jusqu'à attribution explicite ; aucune affectation implicite à toutes les classes n'est permise.
8. **Retrait du contrat large** : seulement après validation du client et migration de toutes les écoles, retirer les permissions des anciennes RPC. Prévoir une fenêtre de retour arrière et des métriques d'erreurs.
9. **Production** : appliquer une migration transactionnelle après sauvegarde, revue SQL/RLS, tests d'accès croisés et accord explicite. Ce document n'autorise aucune exécution en production.

**Règle de sécurité de transition :** ne jamais publier uniquement une migration qui filtre la lecture tout en laissant l'écriture en remplacement de tableaux. Cette combinaison pourrait supprimer des notes hors périmètre et provoquer une perte de données.


## 13. Découverte d'une table d'affectation de classes déjà présente

Une vérification SQL supplémentaire en lecture seule a révélé une table qui n'avait pas été prise en compte dans le premier inventaire :

- `public.edukongo_staff_classes` existe déjà avec les colonnes `school_id uuid`, `user_id uuid`, `cls text`.
- Elle possède une clé primaire `(school_id,user_id,cls)` et une clé étrangère `(school_id,user_id)` vers `edukongo_staff` avec suppression en cascade.
- Elle est activée en RLS, sans aucune politique déclarée et sans privilège direct SELECT/INSERT/DELETE accordé à `authenticated` ni à `anon`.
- Elle contient actuellement **0 ligne**.
- La recherche des fonctions SQL ordinaires installées qui référencent `edukongo_staff_classes` n'a retourné aucune fonction. Les RPC actives `edukongo_staff_read/write/manage` ne l'utilisent donc pas.
- Aucune table `edukongo_staff_subjects` ou autre table de matière liée au personnel n'a été trouvée dans l'inventaire des tables publiques.

### Conséquence

Il ne faut pas recréer une table de classes en doublon. Le chantier doit d'abord comprendre pourquoi `edukongo_staff_classes` a été créée mais n'est ni peuplée ni consommée. Il faudra ensuite la réutiliser ou la faire évoluer de manière compatible, et ajouter le périmètre matière (soit par table dédiée, soit par relation classe/matière validée) sans attribuer automatiquement des classes aux enseignants existants.

La table n'étant actuellement accessible que par des fonctions privilégiées éventuelles et aucune fonction ne la référence, il n'existe pas encore de parcours applicatif complet d'attribution de classes. Il faut concevoir une RPC Directeur pour gérer les affectations et une RPC de lecture/écriture pédagogique qui les applique effectivement. Ne pas créer une politique RLS permissive pour contourner ce constat.

Cette découverte corrige le premier inventaire : **la table d'affectation de classes existe, mais elle est vide et inactive ; l'affectation individuelle par matière n'existe pas.**


## 14. Écart entre les scripts versionnés et les fonctions réellement installées

Une nouvelle lecture SQL en lecture seule du projet Supabase actif a permis de comparer les RPC installées aux scripts présents dans le dépôt. Cet écart est important : les scripts SQL du dépôt ne décrivent pas, à eux seuls, le comportement actuellement exécuté par le projet.

### Fonctions actuellement installées (29 décembre 2026)

- `edukongo_staff_read` vérifie l'appartenance du compte à `edukongo_staff`, puis appelle `edukongo_school_access_check(p_school)` et refuse l'accès si l'abonnement n'est pas autorisé.
- Après ce contrôle, elle renvoie toujours tous les élèves. Elle renvoie toutes les présences et présences par matière à Enseignant, Surveillant et Secrétaire ; toutes les notes, matières et libellés d'enseignants à Enseignant et Secrétaire ; les paiements au Caissier.
- La définition installée ne renvoie pas `schoolProfile`, `events` ni `incidents`. Il ne faut donc pas supposer que les versions calendrier ou discipline du dépôt sont celles qui sont actives.
- `edukongo_staff_write` vérifie également l'accès abonnement, mais permet toujours le remplacement des collections complètes autorisées par rôle. La fonction ne contrôle pas chaque élève, classe ou matière contre une affectation.
- `edukongo_staff_manage` est plus récente que la copie versionnée : lors d'une révocation, elle supprime aussi l'entrée correspondante dans `edukongo_platform_devices`. Cette différence doit être conservée et comprise lors de toute harmonisation.

### Table d'affectations et historique disponible

La table `public.edukongo_staff_classes` est présente dans la base active, avec RLS activé, propriétaire `postgres`, colonnes `school_id uuid`, `user_id uuid`, `cls text`, clé primaire `(school_id,user_id,cls)` et clé étrangère composite vers `edukongo_staff(school_id,user_id)` avec suppression en cascade. Elle contient zéro ligne au moment de la vérification.

La liste des migrations Supabase enregistrées dans le projet contient dix migrations, de `20261225192532` à `20261227115118`, mais aucune entrée ne porte le nom d'une migration d'affectations de classes ou de matières. L'origine exacte de `edukongo_staff_classes` n'est donc pas établie par l'historique de migrations disponible. Il serait incorrect de prétendre qu'elle provient d'un fichier précis ou de la recréer. Il faut retrouver son script d'origine dans les archives de déploiement avant de la modifier.

### Décision technique

1. Conserver les RPC actives en place pendant la préparation : elles assurent actuellement le contrôle d'abonnement et la compatibilité de l'application.
2. Ne pas remplacer maintenant `edukongo_staff_read/write` par des fonctions filtrées : le client actuel dépend du snapshot complet et des patches de collections. Une restriction de lecture seule risquerait de faire perdre des éléments masqués lors d'une écriture.
3. Traiter les versions SQL versionnées comme des scripts de déploiement historiques, pas comme une preuve de l'état installé.
4. Avant toute migration, produire un script de référence consolidé depuis les définitions actives, retrouver l'origine de `edukongo_staff_classes`, puis tester la nouvelle API et le client ensemble sur une base isolée.
5. Maintenir les affectations vides par défaut : aucun enseignant existant ne reçoit automatiquement une classe ou une matière.

Cette comparaison a été réalisée par lecture de métadonnées, de définitions de fonctions et de migrations ; aucune donnée d'élève n'a été consultée, aucune RPC métier n'a été appelée et aucune modification Supabase n'a été exécutée.


## 15. Vérification complémentaire des fonctions privilégiées — 30 décembre 2026

Un inventaire SQL en lecture seule des fonctions SECURITY DEFINER du schéma public a été effectué sur le projet actif. Pour chaque fonction, les droits EXECUTE des rôles anon et authenticated ont été contrôlés, ainsi que la configuration search_path.

Constats :
- Aucune des fonctions privilégiées inventoriées n'accorde EXECUTE à anon, à l'exception des deux fonctions de consultation publique prévues pour l'état de maintenance et les annonces publiées.
- Les fonctions de gestion propriétaire accessibles à authenticated vérifient l'identité propriétaire au moyen de edukongo_platform_owner_check() avant leurs opérations sensibles.
- Les fonctions privilégiées utilisent un search_path vide ou une liste explicite ; les références aux objets dans les fonctions à chemin vide sont qualifiées par leur schéma.
- Les opérations de paiement sensibles de rappel et de mise à jour de référence restent réservées à service_role et ne sont pas exécutables par anon ou authenticated selon les privilèges interrogés.
- Cet inventaire ne constitue pas une preuve complète de sécurité fonctionnelle : les contrôles métier de chaque RPC, les politiques RLS, les chemins d'appel et les interactions entre fonctions doivent toujours être examinés individuellement.

Aucune fonction, permission, politique, table ou donnée n'a été modifiée. Cette vérification est strictement une observation de métadonnées et de définitions SQL ; elle ne valide pas les parcours en conditions réelles.


## 16. Minimisation des champs des notes dans la vue préparatoire — 30 décembre 2026

La fonction de filtrage préparatoire a été renforcée : après filtrage par élève, classe et matière autorisés, les lignes de notes ne conservent désormais que les champs métier observés dans la structure active des notes (sid, subject, term, coef, note). Les métadonnées additionnelles éventuelles ne sont plus recopiées dans cette vue.

Un test unitaire a été ajouté avec des champs supplémentaires simulant un identifiant interne, un commentaire de correction, un créateur et des métadonnées arbitraires ; il vérifie que seuls les cinq champs métier sont retournés.

Précaution de portée : la vérification SQL de structure a montré que subjectAttendance est actuellement de type objet dans les deux établissements inspectés et ne contenait aucune clé au moment du contrôle. Le module préparatoire ne transmet pas cette collection : il retourne systématiquement un objet vide et refuse les écritures correspondantes, car le format observé ne permet pas de prouver la matière associée à chaque présence. Toute réactivation nécessitera un schéma explicite et des tests de compatibilité. Aucune donnée d'élève n'a été lue pour cette vérification, seulement les types JSON et les noms de clés.

Cette modification demeure une protection préparatoire côté module JavaScript : elle n'est pas appelée par les RPC actives et ne réduit pas à elle seule les données actuellement accessibles dans l'application.
