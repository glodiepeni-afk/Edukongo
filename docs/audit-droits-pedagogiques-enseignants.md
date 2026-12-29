# Audit des droits pédagogiques du personnel

## Constat sur le code actuel

L'accès du personnel est vérifié côté serveur par appartenance à une école et par rôle, mais les autorisations pédagogiques ne sont pas encore limitées à des classes et matières attribuées individuellement.

Dans `EduKongo-Equipe.sql` :
- `edukongo_staff_read` renvoie aux enseignants la collection complète des élèves, des notes, des matières et des enseignants de l'établissement.
- `edukongo_staff_write` autorise le remplacement des collections `grades`, `attendance`, `subjectAttendance` et `subjects` pour le rôle Enseignant.
- La table `edukongo_staff` ne contient que `school_id`, `user_id` et `staff_role`; aucune attribution de classe ou de matière n'est présente.

Le fichier `EduKongo-Calendrier-Enseignants.sql` ajoute un contrôle spécifique pour les sujets d'examen soumis par un enseignant, mais ne met pas en place une attribution de classes/matières pour la saisie des notes.

L'interface affiche également les rubriques « Matières », « Notes » et « Bulletins » aux enseignants. Les noms des professeurs enregistrés dans `db.teachers` sont des libellés d'affichage, pas une identité vérifiable ni une règle d'autorisation.

## Conséquence

Le contrôle actuel protège le périmètre de l'établissement et le rôle général, mais ne satisfait pas encore la règle métier attendue : un enseignant ne doit accéder qu'aux classes et matières que la direction lui a attribuées. Une restriction uniquement dans l'interface serait insuffisante, car les RPC serveur acceptent actuellement des collections complètes.

## Correction nécessaire avant généralisation

Préparer une migration dédiée, après validation sur un environnement de test :
1. Table d'affectations par établissement, utilisateur, classe et matière, avec contraintes d'unicité et références cohérentes.
2. Fonctions serveur de lecture qui ne renvoient à l'enseignant que les élèves des classes affectées, les notes des matières affectées et les données strictement nécessaires.
3. Écriture serveur qui valide chaque ligne et chaque clé contre les affectations actuelles, et fusionne les éléments autorisés au lieu de remplacer des collections entières.
4. Protection contre la suppression ou la modification des notes d'un autre enseignant, d'une autre matière ou d'une autre classe.
5. Tests SQL/API avec deux enseignants, plusieurs classes et matières, y compris tentatives d'accès croisé et révocation d'une affectation.
6. Interface Directeur pour attribuer et retirer les classes/matières, et interface enseignant dérivée des affectations serveur.

Ne pas déployer une migration partielle ni considérer une simple dissimulation de boutons comme une sécurité. Les scripts Supabase existants et les données en production doivent rester inchangés jusqu'à ce que la migration soit testée et approuvée.
