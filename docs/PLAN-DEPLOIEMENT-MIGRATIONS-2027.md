# Plan de déploiement des protections EduKongo — 2027

Ce document accompagne la PR #42. Il ne constitue pas une autorisation d'exécuter les scripts sur le projet réel.

## Règles impératives

- Faire une sauvegarde vérifiable du projet et des données avant toute migration.
- Tester les scripts sur une copie représentative du projet existant, pas uniquement sur une base PostgreSQL vide.
- Exécuter les migrations une par une, dans une fenêtre de maintenance, puis contrôler les résultats avant de poursuivre.
- Ne jamais réinitialiser les tables, supprimer des comptes, réattribuer les années scolaires historiques ou renuméroter des reçus officiels.
- Ne pas déployer les nouvelles fonctions de paiement avant que la migration tarifaire correspondante soit validée et installée.
- Ne pas activer le nouveau contrôle enseignant avant d'avoir préparé les affectations de chaque enseignant. Sans affectation active, l'accès enseignant doit rester refusé.
- Prévoir une procédure de retour arrière testée. Ne pas annuler une migration en supprimant des données métier.

## Dépendances vérifiées dans les scripts

1. `EduKongo-Supabase.sql` : schéma scolaire de base.
2. `EduKongo-Equipe.sql` : comptes et rôles du personnel; dépend du schéma de base.
3. `EduKongo-Inscriptions.sql` : demandes d'inscription; dépend du schéma de base et de la table du personnel/administration telle que documentée dans le script.
4. `EduKongo-Portail-Eleves.sql` : comptes élèves; dépend de `EduKongo-Supabase.sql`.
5. `EduKongo-Cloture-Periodes.sql` : protection des périodes; dépend de la table des écoles et de son champ de données.
6. `EduKongo-Affectations-Enseignants.sql` : dépend de `EduKongo-Equipe.sql`; installer après le verrou des périodes lorsqu'il est retenu.
7. `EduKongo-Directeur-Etudes.sql` : dépend de `EduKongo-Equipe.sql` et de `EduKongo-Affectations-Enseignants.sql`.
8. `EduKongo-Platform-Owner.sql` : dépend au minimum du schéma de base, de `EduKongo-Inscriptions.sql` et de `EduKongo-Portail-Eleves.sql`. L'identifiant du propriétaire doit être initialisé séparément selon les instructions à la fin du script.
9. `EduKongo-Tarifs-2027.sql` : dépend des tables et fonctions de paiement déjà présentes (`edukongo_payment_orders`, `edukongo_manual_payment_requests` et leurs RPC). Vérifier la migration de paiement actuellement installée avant de l'exécuter; ne pas supposer qu'un projet ancien possède exactement ces objets.

Les scripts historiques `EduKongo-Admin-Discipline.sql` et `EduKongo-Calendrier-Enseignants.sql` restent à installer selon leurs propres prérequis. Leur ordre relatif doit être confirmé sur une copie du schéma réellement utilisé avant toute installation.

## Contrôles après chaque migration

- Le script se termine sans erreur et sa transaction est validée.
- Les écoles, élèves, notes, présences, paiements, reçus et comptes existants ont le même nombre et les mêmes identifiants qu'avant.
- Les administrateurs conservent leur accès; les autres rôles ne reçoivent pas de droits supplémentaires.
- Les nouvelles affectations sont explicitement attribuées et testées par classe et matière.
- Les clôtures anciennes restent immuables et les périodes ouvertes restent modifiables selon les droits.
- Les reçus existants gardent leurs numéros; toute collision historique bloque l'attribution de nouveaux numéros et déclenche une revue, sans correction automatique.
- Les anciens abonnements gardent leur durée historique; les nouveaux montants sont interprétés à partir du type de forfait enregistré, pas du montant seul.
- Les fonctions de paiement sont testées en environnement de recette avec des références fictives avant toute activation réelle.

## État des vérifications disponibles

La CI de la PR #42 a validé le commit documentaire `69eb8a50c02a1b7ec6ca56ace18b3c257875d3fa` (exécution GitHub Actions `53170780599`) : 108 tests automatisés, la compilation et les tests SQL jetables pour les protections de clôture et d'affectations. Le script SQL de test (`tests/sql/run.sh`) ne rejoue pas l'ensemble des migrations ni la migration tarifaire sur un schéma complet. Ces tests ne prouvent pas à eux seuls la compatibilité avec le schéma réel existant, ni le bon fonctionnement de toutes les migrations propriétaire et paiement sur les données de production.

Aucune migration de ce plan ne doit être exécutée sur le projet réel sur la seule base du résultat de cette CI.
