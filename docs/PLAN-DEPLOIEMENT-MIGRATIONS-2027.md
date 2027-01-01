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
5. `EduKongo-Platform-Owner.sql` : dépend au minimum du schéma de base, de `EduKongo-Inscriptions.sql` et de `EduKongo-Portail-Eleves.sql`. L'identifiant du propriétaire doit être initialisé séparément selon les instructions à la fin du script.
6. `EduKongo-OpenPay.sql` : crée les commandes de paiement, les abonnements et les RPC OpenPay. Sa RPC de création vérifie également le statut de l'école dans les contrôles du propriétaire; installer après `EduKongo-Platform-Owner.sql`.
7. `EduKongo-Paiement-MTN-Manuel.sql` : crée les demandes de paiement manuel et leurs RPC; son en-tête exige `EduKongo-OpenPay.sql` et `EduKongo-Platform-Owner.sql`.
8. `EduKongo-Paiement-MTN-Airtel-Migration.sql` : ajoute Airtel au flux manuel; dépend de `EduKongo-Paiement-MTN-Manuel.sql`.
9. `EduKongo-Tarifs-2027.sql` : dépend des deux tables et des RPC de paiement précédentes, ainsi que de la vérification propriétaire. Pour le flux manuel, installer après la migration MTN/Airtel afin que la signature à six paramètres soit remplacée par la nouvelle signature à sept paramètres. La migration tarifaire retire ensuite les anciennes signatures devenues obsolètes.

Les scripts académiques et de personnel restent à installer selon leurs propres prérequis : `EduKongo-Cloture-Periodes.sql` dépend de la table des écoles et de son champ de données; `EduKongo-Affectations-Enseignants.sql` dépend de `EduKongo-Equipe.sql` et doit être installé après le verrou des périodes lorsqu'il est retenu; `EduKongo-Directeur-Etudes.sql` dépend de l'équipe et des affectations. Les scripts historiques `EduKongo-Admin-Discipline.sql` et `EduKongo-Calendrier-Enseignants.sql` restent à installer selon leurs propres prérequis. Leur ordre relatif doit être confirmé sur une copie du schéma réellement utilisé avant toute installation.

10. `EduKongo-Caisse-Securisee.sql` : à appliquer après `EduKongo-Equipe.sql`, `EduKongo-Affectations-Enseignants.sql` et `EduKongo-Directeur-Etudes.sql`. Il conserve les restrictions d'affectation des enseignants, retire l'écriture générique des paiements pour le Caissier, protège l'historique contre les modifications directes et ajoute la confirmation atomique commune à la Direction et au Caissier. À déployer uniquement avec la version applicative correspondante.

### Point de vigilance OpenPay

Le callback actuel lance le traitement en arrière-plan et répond immédiatement. Si la vérification distante ou l'application SQL échoue après cet accusé de réception, l'échec est journalisé, mais le code examiné ne montre pas de file durable ni de mécanisme explicite de nouvelle tentative. La validation serveur empêche l'activation sur une notification non vérifiée, mais elle ne garantit pas à elle seule qu'un paiement réel sera finalement rapproché. Avant production, prévoir et tester une réconciliation des commandes en attente avec l'état réel OpenPay, ainsi qu'un mécanisme de reprise idempotent. Ne pas modifier le statut d'une commande ou d'un abonnement historique pendant cette vérification.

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

La CI de la PR #42 a validé le commit `9c2e066bba79e3b45070d56f88bc024ec4a07b96` (exécution GitHub Actions `53219147463`) : 116 tests Node réussis, compilation de production réussie et tests SQL sur des bases PostgreSQL jetables. Le contrôle SQL inclut maintenant la confirmation des paiements, les droits Caissier/Direction, les écritures directes refusées, l'idempotence et des appels simultanés entre deux caissiers. Ces tests ne remplacent pas une répétition de la migration sur une copie représentative du schéma réel.

Aucune migration de ce plan ne doit être exécutée sur le projet réel sur la seule base du résultat de cette CI.

## Audit ciblé des paiements — 1er janvier 2027

### Résultat du contrôle du callback

- Le traitement est lancé avec `EdgeRuntime.waitUntil`, puis la requête reçoit immédiatement un accusé HTTP 200.
- La fonction vérifie la transaction auprès d'OpenPay avant d'appeler la procédure serveur qui met à jour le paiement et l'abonnement.
- Les erreurs de vérification distante ou d'application SQL sont journalisées après l'accusé de réception. Le code examiné ne persiste pas ces échecs dans une file de reprise.
- Aucun mécanisme de réconciliation planifiée ou de reprise idempotente n'a été identifié dans les fichiers de paiement examinés. Le contrat OpenPay concernant les nouvelles tentatives de notification n'a pas été confirmé indépendamment.
- En conséquence, un paiement réel peut nécessiter une vérification manuelle si le traitement différé échoue. Ne pas considérer le simple accusé HTTP comme une preuve d'activation ou de rapprochement final.

### Incohérence historique à résoudre avant la migration tarifaire

- Les scripts initiaux `EduKongo-OpenPay.sql` et `EduKongo-Paiement-MTN-Manuel.sql` limitent les montants acceptés par leurs contraintes à 1 600, 2 600 et 4 800 FCFA.
- La migration tarifaire conserve pourtant une règle de compatibilité indiquant que les demandes historiques à 5 200 FCFA sont annuelles.
- La migration tarifaire ne modifie pas les contraintes de montant existantes. Sur une installation créée exactement avec les scripts examinés, une demande à 5 200 FCFA n'aurait donc pas pu être enregistrée par ces tables.
- Cette différence peut refléter une évolution du schéma réel ou une autre version historique, mais les fichiers seuls ne permettent pas de le confirmer. Avant toute migration, comparer les contraintes et les montants historiques réels sur une copie représentative, puis définir une règle documentée. Ne pas modifier ni reclasser automatiquement les paiements existants.

### Validation manquante

- Le script `tests/sql/run.sh` ne charge pas les scripts OpenPay, MTN manuel, Airtel et tarifs dans leur ordre complet.
- La CI actuelle valide les tests Node, la compilation et les tests SQL de clôture/affectations, mais ne démontre pas l'exécution intégrale de la migration tarifaire sur un schéma de paiement représentatif.
- Une suite SQL isolée doit d'abord créer le schéma préalable attendu, appliquer les quatre scripts de paiement dans l'ordre documenté, puis vérifier les signatures RPC, les droits, les contraintes, les forfaits actuels et les cas historiques. Elle doit aussi vérifier qu'aucune ligne historique n'est modifiée.
- Cette validation doit être réalisée sur une base jetable ou une copie anonymisée. Aucun test de migration ne doit être lancé sur le projet réel.



## État de la migration de caisse — 1er janvier 2027

- Le script `EduKongo-Caisse-Securisee.sql` est préparé dans la branche de la PR #42. Il doit être appliqué après les migrations de personnel et d'affectations.
- La synchronisation de Direction conserve les paiements déjà présents sur le serveur et transmet les nouveaux enregistrements locaux par l'opération dédiée. La synchronisation Caissier utilise le même parcours.
- Le verrou serveur sérialise les encaissements d'un même établissement. Les identifiants stables rendent les reprises idempotentes ; les numéros historiques restent inchangés et les collisions suspendent les nouvelles émissions.
- Les mises à jour directes de l'historique des paiements sont bloquées. Les paiements locaux historiques absents du serveur restent conservés sur leur appareil et ne sont pas transformés automatiquement en quittances officielles.
- CI réussie sur le commit `9c2e066bba79e3b45070d56f88bc024ec4a07b96` : 116 tests Node, compilation et tests SQL jetables, y compris concurrence multi-caissiers.
- La migration n'a pas été appliquée au projet réel. Avant production : sauvegarde vérifiable, répétition sur copie représentative, vérification des anciens numéros et déploiement coordonné de la migration et de l'application.
