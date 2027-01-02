# Précontrôle avant déploiement final — 2 janvier 2027

## Décision

**NO-GO pour le déploiement en production à ce stade.** Les aperçus applicatifs sont disponibles et les validations automatisées principales sont vertes, mais le schéma réellement actif n'a pas encore reçu les protections et contrats attendus par cette version. Ce document consigne les contrôles en lecture seule ; aucune donnée ni configuration de production n'a été modifiée.

## Vérifications effectuées

- Le projet de données est actif et accessible.
- L'historique des migrations actuellement enregistrées s'arrête à `20261230213836` (`owner_approved_school_registration`).
- Les structures attendues pour les affectations enseignant et les autorisations d'écriture de caisse ne sont pas encore présentes.
- Les déclencheurs serveur de protection des périodes clôturées et de l'historique des paiements ne sont pas installés.
- Les colonnes de classification de forfait ne sont pas encore présentes sur les commandes de paiement.
- Instantané de contrôle : 2 établissements et 3 dossiers élèves enregistrés ; 8 comptes d'authentification (dont 6 confirmés), mais aucun lien directeur/école ni personnel/école. Les deux établissements ont déjà des dates d'essai enregistrées et actuellement valides : ne pas les réinitialiser. Aucun forfait ni abonnement payant n'est configuré. Neuf commandes de paiement historiques sont en échec ; les conserver telles quelles. Les coordonnées générales présentes dans les fiches établissement ne constituent pas une preuve d'identité du compte directeur. Il est donc impossible d'associer automatiquement les comptes sans risque d'attribuer une école à la mauvaise personne. Ces comptes, essais, paiements et dossiers doivent rester intacts jusqu'à vérification.
- Des commandes de paiement historiques en échec existent. Elles doivent rester inchangées et ne doivent pas être requalifiées à partir du montant seul.
- Le propriétaire confirmé existe ; la fonction de vérification actuellement en production conserve encore une règle d'identité historique. Le script de propriétaire de la branche doit être vérifié sur une copie avant remplacement.
- Le contrôle de sécurité signale la protection contre les mots de passe compromis désactivée. Plusieurs fonctions privilégiées sont signalées parce qu'elles sont exécutables par des rôles authentifiés ; leurs contrôles internes et leurs droits doivent être vérifiés fonction par fonction. Deux fonctions de lecture sont accessibles anonymement ; confirmer que cette exposition est volontaire et limiter les données retournées.
- La PR #42 a réussi son workflow automatisé : 122 tests, compilation et scénarios SQL jetables couverts.
- La PR #47 a corrigé un premier test qui simulait les fonctions propriétaires : le scénario charge maintenant les scripts réels de base, équipe, inscriptions, portail et propriétaire, puis OpenPay, MTN/Airtel et tarifs. La CI sur le commit corrigé `bcfe70a9591646915a49e94a8b57a2c1448d7fcc` a réussi (exécution #5, `53285066315`), y compris compilation et tous les scénarios SQL du runner. Cette réussite porte sur PostgreSQL jetable, pas sur la base réelle.
- Les PR #43 à #47 restent ouvertes et non fusionnées ; la PR #45 n'a pas de résultat Actions associé à son commit contrôlé. Les aperçus Cloudflare ne remplacent pas les tests d'intégration.

## Conditions bloquantes avant production

1. Réaliser une sauvegarde complète, vérifier son intégrité et répéter une restauration sur une copie isolée.
2. Réconcilier chaque établissement existant avec son compte directeur légitime ; confirmer les comptes du personnel sans créer de doublons ni supprimer d'identités.
3. Préparer et valider les affectations enseignant (classes et matières) avant d'activer le refus d'accès sans affectation.
4. Sur une copie représentative du schéma courant, exécuter tous les scripts dans l'ordre documenté, y compris les scripts de personnel, propriétaire, OpenPay, MTN/Airtel, tarifs, clôtures, affectations, direction des études et caisse. La chaîne de paiement seule est désormais testée sur une base jetable ; les migrations complémentaires doivent être incluses dans une répétition représentative.
5. Vérifier que la migration tarifaire applique les nouveaux forfaits (1 600 FCFA trimestriel et 2 600 FCFA annuel) via un code de forfait explicite, tout en conservant les commandes historiques sans les reclasser ni les modifier.
6. Vérifier les permissions et les contrôles internes de toutes les fonctions privilégiées, puis activer la protection contre les mots de passe compromis dans les paramètres Auth.
7. Définir une procédure fiable de rattachement des comptes Auth aux deux établissements à partir d'une preuve de propriété/gestion vérifiée ; ne pas déduire ces liens des adresses de contact publiques.
8. Configurer et tester les forfaits, puis vérifier les parcours d'abonnement avant d'activer les restrictions d'expiration.
9. Tester les parcours en recette : connexion direction/personnel, affectations, synchronisation multi-appareils, clôture et historique, caisse, OpenPay, MTN/Airtel, expiration d'abonnement et portail parents/élèves.
10. Déployer l'application après validation de la compatibilité de la base, puis effectuer les contrôles de fumée et surveiller les erreurs. Prévoir une procédure de retour arrière applicative et de reprise des paiements.

## Ordre de livraison recommandé

- Étape A — sauvegarde vérifiée et copie de recette représentative.
- Étape B — réconciliation des identités, des affectations et des forfaits.
- Étape C — répétition intégrale de toutes les migrations et tests SQL sur cette copie.
- Étape D — revue sécurité Auth/RPC et validation métier.
- Étape E — approbation explicite du propriétaire, migrations production une par une.
- Étape F — déploiement applicatif, vérifications post-déploiement et surveillance.

## Limites et protection des données

Ce précontrôle est en lecture seule. Aucun script SQL de la PR #42 ou #47 n'a été appliqué à la base réelle ; aucun compte, paiement, reçu, abonnement ou résultat scolaire n'a été modifié. Les validations CI s'exécutent sur des environnements jetables et ne remplacent pas une sauvegarde restaurée, une copie anonymisée représentative ni des tests avec les comptes réels.

Aucune fusion dans la branche principale ni aucun déploiement de production n'est effectué par ce précontrôle.
