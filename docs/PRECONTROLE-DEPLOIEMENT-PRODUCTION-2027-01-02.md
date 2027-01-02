# Précontrôle avant déploiement final — 2 janvier 2027

## Décision

**NO-GO pour le déploiement en production à ce stade.** Les aperçus applicatifs sont disponibles et la CI de la PR #42 est verte, mais le schéma réellement actif n'a pas encore reçu les protections et contrats attendus par cette version. Ce document consigne les contrôles en lecture seule ; aucune donnée ni configuration de production n'a été modifiée.

## Vérifications effectuées

- Le projet de données est actif et accessible.
- L'historique des migrations actuellement enregistrées s'arrête à `20261230213836` (`owner_approved_school_registration`).
- Les structures attendues pour les affectations enseignant et les autorisations d'écriture de caisse ne sont pas encore présentes.
- Les déclencheurs serveur de protection des périodes clôturées et de l'historique des paiements ne sont pas installés.
- Les colonnes de classification de forfait ne sont pas encore présentes sur les commandes de paiement.
- Les liens de direction et de personnel des établissements existants doivent être réconciliés avant d'activer les nouvelles restrictions. L'état observé ne permet pas de supposer que les directeurs et personnels sont déjà correctement rattachés.
- Des commandes de paiement historiques en échec existent. Elles doivent rester inchangées et ne doivent pas être requalifiées à partir du montant seul.
- Le propriétaire confirmé existe ; la fonction de vérification actuellement en production conserve encore une règle d'identité historique. Le script de propriétaire de la branche doit être vérifié sur une copie avant remplacement.
- Le contrôle Supabase signale la protection contre les mots de passe compromis désactivée. Plusieurs fonctions privilégiées sont signalées parce qu'elles sont exécutables par des rôles authentifiés ; leurs contrôles internes et leurs droits doivent être vérifiés fonction par fonction. Les deux fonctions accessibles anonymement sont des lectures publiques de l'état de maintenance et des annonces publiées, à confirmer comme exposition volontaire.

## Conditions bloquantes avant production

1. Réaliser une sauvegarde complète, vérifier son intégrité et répéter une restauration sur une copie isolée.
2. Réconcilier chaque établissement existant avec son compte directeur légitime ; confirmer les comptes du personnel sans créer de doublons ni supprimer d'identités.
3. Préparer et valider les affectations enseignant (classes et matières) avant d'activer le refus d'accès sans affectation.
4. Sur une copie représentative du schéma courant, exécuter les scripts dans l'ordre documenté, notamment les scripts préalables de personnel, propriétaire, OpenPay, MTN/Airtel, tarifs, clôtures, affectations, direction des études et caisse.
5. Ajouter une suite d'intégration SQL qui charge réellement les scripts de paiement dans leur ordre complet. Les tests unitaires et les tests SQL jetables actuels ne remplacent pas cette répétition.
6. Vérifier que la migration tarifaire applique les nouveaux forfaits (1 600 FCFA trimestriel et 2 600 FCFA annuel) via un code de forfait explicite, tout en conservant les commandes historiques sans les reclasser ni les modifier.
7. Vérifier les permissions et les contrôles internes de toutes les fonctions privilégiées, puis activer la protection contre les mots de passe compromis dans les paramètres Auth.
8. Tester les parcours réels en recette : connexion direction/personnel, affectations, synchronisation multi-appareils, clôture et historique, caisse, OpenPay, MTN/Airtel, expiration d'abonnement et portail parents/élèves.
9. Déployer l'application après validation de la compatibilité de la base, puis effectuer les contrôles de fumée et surveiller les erreurs. Prévoir une procédure de retour arrière applicative et de reprise des paiements.

## Ordre de livraison recommandé

- Étape A — sauvegarde vérifiée et copie de recette représentative.
- Étape B — réconciliation des identités et des affectations.
- Étape C — répétition intégrale des migrations et des tests SQL de paiement.
- Étape D — revue sécurité Auth/RPC et validation métier.
- Étape E — approbation explicite du propriétaire, migrations production une par une.
- Étape F — déploiement applicatif, vérifications post-déploiement et surveillance.

## Limites et protection des données

Ce précontrôle est en lecture seule. Aucun script SQL de la PR #42 n'a été appliqué à la base réelle ; aucun compte, paiement, reçu, abonnement ou résultat scolaire n'a été modifié. La PR #42 a réussi 122 tests Node, la compilation de production et les scénarios SQL jetables de clôture, d'affectation et de paiement couverts par son workflow. Cette réussite ne prouve pas encore que tous les scripts se rejouent correctement sur le schéma de production existant.

Les PR #43 à #45 restent des propositions séparées. Aucune fusion dans la branche principale ni aucun déploiement de production n'est effectué par ce précontrôle.
