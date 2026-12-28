# Audit de cohérence des rôles : interface, synchronisation et RPC

> Audit statique de la branche de travail. Ce document ne modifie aucun droit et ne constitue pas une validation de sécurité en production.

## Résumé

L'application possède trois couches de droits distinctes :
1. Les rubriques visibles dans l'interface (`RIGHTS` / `allowed()`).
2. Les champs que le client tente d'envoyer à la synchronisation (`staffWritable`).
3. Les champs que la RPC `edukongo_staff_write` accepte réellement, et les données que `edukongo_staff_read` renvoie.

La couche serveur est déterminante. Une rubrique masquée dans l'interface n'est pas une protection API ; inversement, un écran visible qui envoie un champ refusé par la RPC provoque une erreur fonctionnelle.

## Constats vérifiés dans le code

### A. Les restrictions de l'interface sont locales

`allowed(role)` consulte `localStorage` (`edukongo.blocks`) pour masquer des rubriques. Ces restrictions ne constituent pas une autorisation serveur. Un utilisateur peut modifier son stockage local ; les RPC doivent donc continuer à vérifier chaque action indépendamment.

### B. L'administrateur initial est présenté comme « Directeur »

Dans `edukongo_staff_read`, un utilisateur présent dans `edukongo_school_admins` reçoit le rôle `Directeur`, même si aucun rôle professionnel n'est enregistré dans `edukongo_staff`.

Conséquence : l'autorité technique initiale et la fonction professionnelle sont fusionnées dans la réponse API. Le code actuel traite donc cet administrateur comme le profil Directeur dans l'interface. Ce comportement doit être clarifié avant de changer le contrat : les comptes historiques et le démarrage d'une école en dépendent.

### C. Les profils Promoteur et Directeur reçoivent le document JSON complet

La RPC de lecture renvoie `d` sans filtrage pour ces deux rôles. Cela inclut potentiellement toutes les propriétés actuelles et futures du document d'établissement, au lieu d'une liste positive de champs autorisés. La RPC d'écriture leur autorise également un ensemble très large : identité, profil, élèves, présences, notes, paiements, matières, enseignants, incidents, événements et messages aux parents.

Le profil Promoteur est également construit dans l'interface à partir de presque toutes les rubriques, sauf quelques exceptions. La séparation entre gouvernance, pédagogie, finances et administration technique n'est donc pas suffisamment explicite.

### D. Écart précis sur le profil Proviseur

- Le client déclare `schoolProfile` inscriptible pour Proviseur dans `staffWritable`.
- La RPC `edukongo_staff_write` ne l'inclut pas dans sa liste `allowed` pour Proviseur.
- Le menu Paramètres est pourtant visible pour Proviseur.

C'est un écart de contrat : selon les sous-écrans, une modification peut être tentée puis rejetée par le serveur. Il ne faut pas simplement ajouter tout `schoolProfile` à la liste SQL : ce JSON regroupe des paramètres hétérogènes (identité, coordonnées, calendrier, frais, emploi du temps, etc.). Il faut d'abord inventorier les clés exactes écrites par chaque écran et les répartir par domaine.

### E. Gestion du personnel

La RPC `edukongo_school_can_manage_staff` permet la gestion du personnel aux administrateurs initiaux et aux rôles Promoteur, Directeur et Proviseur. La RPC `edukongo_staff_manage` empêche les profils délégués d'attribuer Promoteur/Directeur, mais leur permet de gérer les autres rôles.

Ce pouvoir doit être rapproché des fonctions réglementaires, des délégations réelles et du type d'établissement. Il ne faut pas le confondre avec la nomination d'un responsable pédagogique ou avec les droits du propriétaire de la plateforme.

## Matrice serveur actuelle — écriture

| Profil API | Champs autorisés par la RPC |
|---|---|
| Promoteur | school, schoolProfile, students, attendance, subjectAttendance, grades, payments, subjects, teachers, incidents, events, parentMessages |
| Directeur | mêmes champs que Promoteur |
| Proviseur | students, attendance, subjectAttendance, grades, subjects, teachers, incidents, events |
| Directeur des études | students, attendance, subjectAttendance, grades, teachers, incidents, events |
| Censeur | attendance, subjectAttendance, incidents |
| Enseignant | grades, attendance, subjectAttendance, events, avec contrôles d'affectation |
| Surveillant | attendance, subjectAttendance, incidents |
| Secrétaire | students |
| Caissier | payments |

Cette matrice décrit le code actuel, pas la recommandation finale.

## Plan de correction sans rupture

1. **Inventaire des écritures UI** : lister chaque fonction qui modifie `schoolProfile`, `teachers`, `students`, `grades`, `payments`, `events` et les autres champs ; associer chaque clé à un écran et une intention.
2. **Séparer les capacités** : distinguer administration du compte d'établissement, direction pédagogique, gestion financière, secrétariat et discipline. Ne pas déduire une capacité de la seule étiquette de rôle.
3. **Contrat explicite** : publier une matrice de capacités commune à l'interface et aux RPC, mais appliquer toutes les décisions côté serveur.
4. **Découper les données mixtes** : remplacer les écritures globales de `schoolProfile` par des opérations ciblées (calendrier, identité, frais, emploi du temps), avec validations dédiées.
5. **Rétrocompatibilité** : traiter explicitement les comptes historiques administrateurs initiaux ; ne pas renommer leur rôle API avant d'avoir mis à jour le client, les sessions, les appareils et les tests.
6. **Tests d'autorisation** : utilisateur sans adhésion, autre établissement, rôle révoqué, restrictions locales modifiées, rôle hors affectation, champs supplémentaires, clés sensibles dans `schoolProfile`, tentatives de paiement par personnel pédagogique, et changement de rôle en cours de session.
7. **Déploiement** : uniquement après tests PostgreSQL isolés, revue des signatures RPC/GRANT/RLS, test des anciens clients et vérification staging.

## Décision de prudence

Aucun changement de permissions n'est inclus dans cet audit. Les écarts identifiés sont des bloqueurs à traiter dans une PR d'implémentation distincte. Aucune donnée de production n'a été lue ou modifiée par ce document ; aucune migration, fonction Edge ou Worker n'a été déployé.
