# Validation intégrée de la chaîne de paiement — 2 janvier 2027

## Objectif

Rejouer les migrations de propriété et de paiement dans leur ordre documenté, sur PostgreSQL jetable, sans remplacer le schéma propriétaire par des fonctions factices.

## Ordre rejoué

Le scénario `tests/sql/payment-migrations.test.sql` charge dans une base temporaire isolée :

1. `EduKongo-Supabase.sql`
2. `EduKongo-Equipe.sql`
3. `EduKongo-Inscriptions.sql`
4. `EduKongo-Portail-Eleves.sql`
5. `EduKongo-Platform-Owner.sql`
6. `EduKongo-OpenPay.sql`
7. `EduKongo-Paiement-MTN-Manuel.sql`
8. `EduKongo-Paiement-MTN-Airtel-Migration.sql`
9. `EduKongo-Tarifs-2027.sql`

Le propriétaire de test est ajouté après la création du schéma d'autorisation. Aucun identifiant ni donnée de production n'est utilisé.

## Contrôles couverts

- Script propriétaire réel, identité confirmée et droits des fonctions propriétaires.
- Refus des appels anonymes aux RPC protégées.
- Opérations propriétaires de lecture, journalisation et suspension/réactivation dans le bac à sable.
- Conservation des commandes et demandes de paiement historiques.
- Retrait des anciennes signatures RPC et droits des nouvelles signatures.
- OpenPay trimestriel à 1 600 FCFA, durée de 90 jours et callback idempotent.
- Références MTN/Airtel non réutilisables et verrouillage OTP après cinq erreurs.
- Forfait annuel à 2 600 FCFA, validé sur douze mois.
- Arrêt immédiat du script au premier échec SQL via `ON_ERROR_STOP=1`.

## Résultat CI

<badge>Réussi</badge>

Le workflow dédié a terminé avec succès sur le commit `11fedbb5d4f063a1237a68d7642a2c98895ccdfb` :

- Push : exécution GitHub Actions `53284667520` — succès.
- Pull request : exécution GitHub Actions `53284672317` — succès.
- Les étapes de compilation, de construction et de rejeu des scénarios PostgreSQL isolés sont toutes terminées avec succès.

Cette réussite valide les scripts dans un environnement PostgreSQL jetable. Elle ne constitue pas une validation sur la base réelle.

## Limites avant production

- Les données historiques exactes, les comptes réels, les secrets OpenPay, les callbacks réseau et les paramètres Auth ne sont pas couverts par ce bac à sable.
- Une répétition sur une copie anonymisée et représentative du schéma réel reste nécessaire.
- Aucune migration n'a été appliquée au projet Supabase réel.
- Aucun changement n'a été déployé en production.

## Décision

La validation automatisée de la chaîne de paiement sur PostgreSQL jetable est réussie. Le déploiement de production reste bloqué jusqu'à la réconciliation des comptes des établissements, la vérification des paramètres de sécurité Auth et la répétition contrôlée des migrations sur une copie représentative de la base actuelle.
