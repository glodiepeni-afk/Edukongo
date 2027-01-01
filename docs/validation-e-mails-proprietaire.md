# Validation des adresses e-mail par le propriétaire

La rubrique « Validation des e-mails » de la console propriétaire appelle
`/functions/v1/edukongo-owner-email-review`.

## Sécurité
- La fonction exige une session Bearer valide.
- Elle vérifie côté serveur `edukongo_platform_owner_check()` avant toute lecture ou modification.
- La clé privilégiée n’est lue que depuis les secrets d’environnement de la fonction.
- L’approbation confirme l’adresse avec l’API Auth Admin; le refus bloque le compte sans le supprimer.
- Le compte propriétaire connecté ne peut pas être ciblé.

## Prérequis avant activation
- Conserver **Confirm email** activé dans les paramètres Auth. Sinon les inscriptions sont déjà confirmées automatiquement et l’approbation manuelle perd son rôle de barrière.
- Déployer la fonction depuis le projet Supabase avec les secrets standard déjà fournis par Supabase.
- Exécuter les tests de la PR avant toute fusion. Le déploiement de la fonction n’est pas effectué par cette modification.

## Limites
La liste affiche les utilisateurs Auth jusqu’à 2 000 comptes (20 pages de 100). La fonction ne supprime aucun compte et n’approuve aucun établissement. L’approbation d’établissement reste un contrôle distinct dans « Écoles & demandes ».
