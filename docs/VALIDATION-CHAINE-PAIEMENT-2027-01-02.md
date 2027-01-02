# Validation intégrée de la chaîne de paiement — 2 janvier 2027

## Objectif

Rejouer les scripts réels de base scolaire, équipe, inscriptions, portail, propriétaire et paiements dans leur ordre requis, sur PostgreSQL jetable. Les fonctions de contrôle propriétaire ne sont pas simulées.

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

Le propriétaire de test est ajouté après installation du vrai schéma propriétaire. Les comptes et identifiants sont fictifs et isolés ; aucune donnée de production n'est utilisée.

## Contrôles couverts

- Création des schémas et fonctions réels des comptes école, équipe, demandes d'inscription, portail élève et propriétaire.
- Vérification de l'identité propriétaire confirmée, des droits RPC, de la consultation, de la journalisation et de la suspension/réactivation.
- Conservation des commandes et demandes de paiement historiques, sans reclassement automatique.
- Retrait des anciennes signatures RPC et droits des nouvelles signatures.
- OpenPay trimestriel à 1 600 FCFA, durée de 90 jours et callback idempotent.
- Références MTN/Airtel non réutilisables et verrouillage OTP après cinq erreurs.
- Paiement manuel annuel à 2 600 FCFA, approbation propriétaire et durée de douze mois.
- Arrêt immédiat au premier échec SQL grâce à `ON_ERROR_STOP=1`, pour chaque scénario SQL du runner.

## Résultat CI

<badge color="success">Réussi</badge>

Le workflow GitHub Actions a terminé avec succès sur le commit `bcfe70a9591646915a49e94a8b57a2c1448d7fcc` :

- Exécution push #5 : `53285066315` — succès.
- Compilation et construction : réussies.
- Scénarios PostgreSQL isolés, incluant le vrai script propriétaire et les scripts d'inscription/équipe/portail : réussis.

Le runner exécute aussi les tests de clôture, d'affectations enseignant et de concurrence de caisse sur des bases temporaires. La réussite valide ces scénarios de laboratoire, pas la base réelle.

## Limites avant production

- Les comptes réels, leurs rattachements aux établissements, les données historiques exactes, les secrets OpenPay, les callbacks réseau et les paramètres Auth ne sont pas couverts par ce bac à sable.
- Une répétition sur une copie anonymisée et représentative du schéma réel reste nécessaire.
- Aucun script n'a été appliqué au projet Supabase réel.
- Aucun changement n'a été déployé en production.

## Décision

La chaîne de scripts propriétaire et paiement a réussi la répétition automatisée sur PostgreSQL jetable. La production reste bloquée jusqu'à la sauvegarde/restauration vérifiée, la réconciliation des comptes existants, la configuration des forfaits, la revue des droits Auth/RPC et la répétition contrôlée de l'ensemble des migrations restantes sur une copie représentative de la base actuelle.
