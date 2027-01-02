# Validation intégrée de la chaîne de paiement — 2 janvier 2027

## Objectif

Compléter les tests PostgreSQL jetables pour rejouer les migrations de propriété et de paiement dans leur ordre documenté, au lieu de remplacer le schéma propriétaire par des fonctions factices.

## Ordre rejoué par le test

Le scénario `tests/sql/payment-migrations.test.sql` charge désormais, dans une base temporaire isolée :

1. `EduKongo-Supabase.sql`
2. `EduKongo-Equipe.sql`
3. `EduKongo-Inscriptions.sql`
4. `EduKongo-Portail-Eleves.sql`
5. `EduKongo-Platform-Owner.sql`
6. `EduKongo-OpenPay.sql`
7. `EduKongo-Paiement-MTN-Manuel.sql`
8. `EduKongo-Paiement-MTN-Airtel-Migration.sql`
9. `EduKongo-Tarifs-2027.sql`

Le propriétaire de test est ajouté après la création du schéma d'autorisation, comme lors du bootstrap documenté. Aucun identifiant ni donnée de production n'est utilisé.

## Contrôles ajoutés ou renforcés

- Exécution du véritable script propriétaire et contrôle de l'identité confirmée.
- Vérification de l'accès aux fonctions propriétaires : rôle authentifié autorisé à appeler les RPC protégées, rôle anonyme refusé.
- Vérification des opérations propriétaires de lecture, journalisation et suspension/réactivation dans le bac à sable.
- Conservation d'une commande OpenPay et d'une demande manuelle historiques sans réécriture du montant, du statut ou du code de forfait.
- Vérification que les anciennes signatures RPC de paiement sont retirées et que les nouvelles signatures ont les droits attendus.
- Confirmation OpenPay à 1 600 FCFA, durée trimestrielle d'au moins 89 jours, et callback répété sans double prolongation.
- Référence MTN/Airtel non réutilisable et verrouillage après cinq erreurs OTP.
- Vérification d'une demande manuelle approuvée à 2 600 FCFA comme nouveau forfait annuel de 12 mois.

## Limites

- Cette suite est une répétition sur PostgreSQL jetable, pas une copie de la base réelle.
- Elle ne valide pas les données historiques exactes, les comptes authentifiés réels, les secrets OpenPay, les callbacks réseau, ni les paramètres Auth du projet.
- Elle ne remplace pas une restauration de sauvegarde ni une répétition sur une copie anonymisée et représentative du schéma de production.
- Elle n'applique aucune migration au projet Supabase réel et ne déclenche aucun déploiement de production.

## Statut

Les assertions ont été ajoutées au dépôt. Le workflow CI actuellement présent dans le dépôt ne se déclenche que pour les PR ciblant `main`, alors que cette PR cible volontairement la branche de travail de Claude afin d'éviter d'embarquer ses changements. Aucun résultat Actions n'est donc disponible pour ce commit. Le script `tests/sql/run.sh` a été renforcé avec `ON_ERROR_STOP=1` pour faire échouer immédiatement la suite à la première erreur SQL. L'exécution effective reste à confirmer dans un environnement PostgreSQL local gratuit avant de considérer cette étape comme validée.
