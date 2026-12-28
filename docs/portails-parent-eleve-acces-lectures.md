# Portails parent et élève — accès et accusés de lecture

Date : 28 décembre 2026  
Projet : EduKongo  
Périmètre : fonctions Supabase et interface du portail parent/élève.

## 1. État de production vérifié en lecture seule

- `edukongo_parent_portal_children()` est la RPC appelée par l'interface. Elle vérifie le compte parent actif et le lien actif, mais ne vérifie pas l'accès à l'établissement avant de retourner les informations minimales de l'enfant.
- Une fonction `edukongo_parent_children()` existante applique déjà `edukongo_school_access_check`, mais l'interface ne l'utilise pas.
- `edukongo_parent_dossier(p_school_id,p_student_id,p_term)` vérifie le lien parent-élève et l'abonnement. En revanche, lorsqu'un message n'a pas de `readAt`, elle réécrit le JSON partagé `edukongo_schools.data.parentMessages` et incrémente la version de l'école.
- `edukongo_student_messages()` vérifie le compte élève actif et filtre les messages par identifiant d'élève, mais ne vérifie pas `edukongo_school_access_check`. Elle réécrit également le JSON partagé et marque les messages lus sans isoler le destinataire.
- La fonction `edukongo_student_bulletin_base()` vérifie déjà le compte élève, l'établissement, l'abonnement et le solde de scolarité. La table des comptes élèves possède une contrainte unique sur `user_id`.
- Les tables parent, liens parent-élève et comptes élèves ont RLS activé, sans politiques directes. Les RPC SECURITY DEFINER constituent donc la frontière d'accès et doivent rester strictement contrôlées.

## 2. Changements préparés sur cette branche

- La liste parent conserve l'identité du compte parent même lorsqu'il n'a pas de lien actif ou que l'établissement est bloqué. Elle renvoie alors un état neutre sans nom ni données d'enfant.
- Les enfants et informations minimales ne sont retournés que lorsque le lien est actif, le dossier existe et l'accès à l'établissement est autorisé.
- La RPC `edukongo_student_messages()` est durcie : contrôle d'abonnement et reçus distincts sur la collection `studentMessages`. Elle reste non exposée aux comptes `authenticated` et n'est pas branchée à l'interface tant qu'un flux dédié de rédaction/publication des messages aux élèves n'existe pas. Les remarques destinées aux parents ne sont donc jamais affichées aux élèves.
- La consultation des messages n'écrit plus dans `edukongo_schools.data` et n'incrémente plus la version de l'école.
- Une table dédiée `edukongo_message_read_receipts` stocke l'accusé par établissement, élève, message, utilisateur et type de destinataire (parent/élève).
- RLS est activé sur cette table et aucun accès direct n'est accordé à `anon` ou `authenticated`. Les RPC contrôlées effectuent les insertions.
- Les anciens champs `readAt` présents dans les messages historiques ne sont pas considérés comme une preuve de lecture pour chaque parent : la réponse calcule désormais `readAt` à partir du reçu du compte connecté.

## 3. Tests PostgreSQL isolés ajoutés

La suite `tests/sql/parent-dossier-fee-guard.test.sql` applique les propositions dans un PostgreSQL 16 jetable. Le job GitHub Actions correspondant a réussi après vérification du maintien du garde-fou annuel sur les frais de scolarité. Les scénarios vérifient :

1. un parent ne voit que le dossier enfant associé et autorisé ;
2. un établissement bloqué ne révèle aucun détail d'enfant dans le sélecteur parent ;
3. deux parents associés au même enfant reçoivent chacun leurs propres accusés ;
4. la lecture d'un parent ne marque pas le message comme lu pour l'autre parent ;
5. les messages de la collection élève possèdent un accusé distinct de ceux des parents, sans exposer les remarques parent-only ;
6. une lecture ne modifie ni le JSON de l'école ni sa version ;
7. les messages élève sont bloqués lorsque l'abonnement de l'établissement ne permet plus l'accès ;
8. le rôle authentifié peut appeler la RPC sécurisée, le rôle anonyme ne le peut pas, et la table de reçus n'est pas directement lisible.

## 4. Limites et précautions

- Le SQL est une proposition dans `supabase/patches/20261228_parent_portal_read_receipts_proposal.sql`, non une migration appliquée.
- Aucune table, RPC, politique, donnée, compte ou abonnement de production n'a été modifié.
- Les tests isolés ne remplacent pas une recette avec de vrais comptes parents/élèves et des sessions Auth de préproduction. Les tests JavaScript et la compilation de l'application ont également réussi dans la CI. Le portail élève ne présente pas encore de messagerie propre : celle-ci devra avoir son propre modèle de publication et ses propres destinataires.
- La publication des remarques pédagogiques et alertes disciplinaires reste un chantier distinct : le statut de notification ne doit pas être confondu avec un accusé de lecture.
- Les notifications push, e-mail ou SMS ne sont pas déclarées actives par ces changements.
