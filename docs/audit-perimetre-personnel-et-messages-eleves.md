# Audit de sécurité — périmètre du personnel et messages élèves

Date : 28 décembre 2026  
Branche d'audit : `feat/student-portal-messages-2026-12-28`

## Décision

**Ne pas activer la messagerie destinée aux élèves et ne pas accorder d'accès supplémentaire à `edukongo_student_messages()` à ce stade.** L'audit en lecture seule des fonctions actuellement présentes en production montre que le périmètre de lecture et d'écriture du personnel n'est pas encore limité aux classes et matières attribuées. Une nouvelle fonction de publication de messages ne doit pas être construite sur ces hypothèses d'autorisation.

Aucune donnée ni fonction de production n'a été modifiée par cet audit.

## Constat vérifié dans les définitions SQL de production

### 1. Lecture du personnel

`public.edukongo_staff_read(p_school uuid)` vérifie l'appartenance du compte à l'établissement et l'accès de l'établissement. Elle renvoie toutefois la collection complète `students` à tous les rôles du personnel autorisés. Pour les rôles Enseignant, Surveillant et Secrétaire, elle renvoie aussi les objets complets `attendance` et `subjectAttendance`. Pour Enseignant et Secrétaire, elle renvoie la collection complète `grades`, ainsi que `subjects` et `teachers`.

La fonction ne filtre pas les élèves, présences ou notes selon les classes et matières attribuées au membre du personnel. La présence d'une table d'affectations ne constitue donc pas, à elle seule, une restriction effective de ces données. Une vérification complémentaire du schéma de production confirme que seule la table `edukongo_staff_classes` existe parmi les tables de classes/matières examinées : `edukongo_staff_subjects` est absente, tout comme les RPC `edukongo_staff_assignments_set`, `edukongo_staff_assignments_list` et `edukongo_staff_has_assignment`. Les affectations matière/classe prévues par la proposition SQL ne sont donc pas actives en production.

### 2. Écriture du personnel

`public.edukongo_staff_write(p_school uuid, p_version bigint, p_patch jsonb)` vérifie le compte du personnel, l'accès de l'établissement, les noms de champs autorisés selon le rôle, le type JSON et la version.

Les champs autorisés pour Enseignant comprennent les collections entières `grades`, `attendance`, `subjectAttendance` et `subjects`. Surveillant peut remplacer les collections entières de présence. Aucun contrôle serveur par élève, classe ou matière attribuée n'est visible dans cette fonction. Le filtrage client `staffWritable` n'est pas une frontière de sécurité : un appel RPC peut être construit sans passer par l'interface.

### 3. Messages du portail élève

La définition actuellement présente en production de `public.edukongo_student_messages()` lit les éléments de `school_data.parentMessages`, filtrés par identifiant élève. Elle marque ensuite des éléments dans cette même collection et met à jour `edukongo_schools.data` ainsi que sa version.

Cela signifie que la fonction active n'est pas une lecture d'une collection distincte de messages publiés aux élèves. Elle ne vérifie pas non plus l'accès abonnement via `edukongo_school_access_check` dans son corps actuel. Il ne faut ni la relier au portail élève ni lui accorder un droit EXECUTE supplémentaire avant correction et tests.

Cette définition de production diffère du comportement proposé dans le patch de PR #20, qui sépare `studentMessages` et les accusés de lecture. Le patch est une proposition non appliquée ; il ne remplace pas la fonction actuellement déployée.

## Travaux requis avant toute messagerie élève

1. Définir un modèle serveur d'affectations fiable (personnel, classe, matière, période et état actif), puis vérifier son schéma et ses contraintes.
2. Faire appliquer les affectations dans les RPC de lecture et d'écriture : ne renvoyer que les élèves et données autorisés ; refuser toute tentative de remplacer des notes ou présences hors périmètre.
3. Éviter les remplacements de collections complètes lorsqu'une mutation ciblée par élève, matière et période est nécessaire. Valider les identifiants et l'appartenance à l'établissement côté serveur.
4. Créer une collection dédiée aux messages élèves, distincte de `parentMessages`, avec un statut de publication explicite, auteur, destinataire/classe, horodatage et traçabilité.
5. Faire vérifier par le serveur le droit de publier, la portée de classe et la correspondance entre message et élève. Le portail élève ne doit lire que les messages publiés destinés à son propre compte.
6. Conserver les accusés de lecture individuels et isolés par compte, sans mutation du document JSON global de l'établissement.
7. Ajouter des tests PostgreSQL isolés couvrant : deux enseignants de classes différentes, une matière non attribuée, un surveillant, un secrétaire, un élève d'un autre établissement, un compte désactivé, un abonnement expiré, un message brouillon, un message publié, et deux parents/élèves avec accusés de lecture indépendants.
8. Vérifier les ACL EXECUTE, RLS, les fonctions SECURITY DEFINER, les privilèges directs et les scénarios d'appel RPC forgé avant toute migration.

## Vérifications et limites

- Définitions des fonctions et privilèges EXECUTE consultés en production en lecture seule.
- Présence des tables/RPC d'affectation vérifiée : `edukongo_staff_classes` existe ; table matières et trois RPC d'affectation absentes.
- `edukongo_staff_read` et `edukongo_staff_write` sont exécutables par le rôle `authenticated`.
- Aucun test destructif ni changement de schéma n'a été effectué en production.
- Aucun parcours navigateur réel ni test mobile réel n'a été effectué.
- Ce document est un audit et une liste de conditions de sortie, pas une correction déployée.

## Conclusion

La prochaine étape sûre est de concevoir et tester d'abord le contrôle d'accès par affectation côté serveur. La messagerie élève viendra ensuite, sur une collection dédiée, sans réutiliser les messages destinés aux parents.
