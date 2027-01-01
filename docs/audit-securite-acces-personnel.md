# Audit de sécurité — accès du personnel

Date : 1er janvier 2027  
Périmètre : branche `claude/bulletins-integres`, lecture seule du modèle existant.  
Statut : audit effectué ; correction fonctionnelle différée pour éviter une restriction erronée ou une perte de données.

## Résumé

**Point critique à traiter avant d'ouvrir largement les accès du personnel en ligne : les droits des enseignants ne sont pas actuellement limités côté serveur à leurs classes et matières autorisées.**

L'application possède un libellé de professeur par couple classe/matière, mais ce libellé est un nom libre destiné à l'affichage. Il ne constitue pas une preuve d'identité et ne peut pas être utilisé pour autoriser un compte connecté.

## Constats vérifiés

1. La fonction de lecture du personnel renvoie actuellement aux comptes ayant le rôle « Enseignant » la liste des élèves ainsi que l'ensemble des notes, matières et libellés de professeurs de l'établissement.
2. La fonction d'écriture autorise actuellement un enseignant à envoyer les collections complètes de notes, présences, présences par matière et matières. Elle ne vérifie pas la classe, la matière ni l'identité du professeur affecté.
3. Le modèle applicatif `teachers` associe une classe et une matière à un texte libre (nom du professeur). Il n'existe pas, dans le modèle vérifié, de relation fiable entre un compte authentifié et les classes/matières approuvées pour ce compte.
4. Les restrictions locales de navigation et les copies hors ligne ne remplacent pas un contrôle d'autorisation côté serveur. Un contrôle uniquement dans l'interface ne sécuriserait pas les données.

## Décision de prudence

Aucune modification automatique des notes, des affectations, des comptes ou des données scolaires n'est effectuée dans cet audit. Aucun changement n'est appliqué à la base de production.

Il serait dangereux de déduire l'identité d'un enseignant à partir de son nom affiché : deux personnes peuvent avoir le même nom, le nom peut être modifié et une affectation peut être obsolète. Il serait également dangereux de filtrer les notes sans connaître précisément les identifiants de classe et le format historique des données.

## Correction recommandée — étape distincte

Avant de réactiver des droits enseignants fins, mettre en place un registre d'affectations approuvées côté serveur, lié à l'identifiant du compte authentifié et à l'établissement. Chaque affectation doit porter une classe et une matière normalisées, son état (en attente, approuvée, révoquée), ainsi que l'identité et la date de validation par la direction.

Les fonctions serveur devront ensuite :

- retourner uniquement les élèves des classes affectées ;
- retourner uniquement les notes des élèves de ces classes et des matières affectées ;
- n'accepter que les modifications de notes correspondant à ces mêmes affectations ;
- refuser toute tentative de modifier le catalogue des matières ou les affectations depuis un compte enseignant ;
- appliquer les mêmes contrôles aux présences et aux présences par matière ;
- préserver les années scolaires, les périodes clôturées et les enregistrements historiques ;
- refuser par défaut les identifiants inconnus, les classes ou matières non approuvées et les demandes ambiguës.

L'interface de direction devra permettre d'approuver et de révoquer les affectations. Les changements devront être accompagnés de tests SQL exécutés sur une base temporaire : accès autorisé, classe non affectée, matière non affectée, autre établissement, révocation, modification de notes clôturées et synchronisation hors ligne.

## Conditions de validation

- Aucun accès à des données hors affectation, même en appelant directement les fonctions serveur.
- Aucun changement de données historiques lors de l'installation de la migration.
- Aucun accès accordé sur la seule base d'un nom de professeur.
- Tests automatisés positifs et négatifs réussis sur une base temporaire.
- Revue du comportement hors ligne et des conflits avant toute mise en service.

## Limites de cet audit

Cet audit établit un défaut dans les autorisations du rôle enseignant du script examiné. Il ne prétend pas certifier l'ensemble des rôles, de toutes les fonctions serveur ni des paramètres de production. Les autres rôles doivent faire l'objet d'une revue séparée avant une mise en service générale.
