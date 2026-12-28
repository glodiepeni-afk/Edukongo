# Audit des parcours parent/élève, de l’administration propriétaire et des demandes d’établissement

Date de l’audit : 28 décembre 2026  
Projet : EduKongo  
Méthode : lecture du code du dépôt et inventaire SQL Supabase en lecture seule. Aucune donnée métier n’a été modifiée.

## Travail d’implémentation ajouté sur la branche PR #19

Après l’audit initial, cette branche contient maintenant un premier lot de code, toujours non déployé :

- Le formulaire d’inscription est devenu un parcours à étapes : identité, secteur, cycles, configuration distincte de chaque cycle, récapitulatif et confirmation.
- Les choix général, technique et mixte sont séparés. Collège seul et lycée seul sont possibles ; un même niveau général et technique conserve deux configurations séparées.
- La console propriétaire affiche les secteurs, cycles et informations de configuration déclarés avant l’approbation.
- Le client appelle un nouveau contrat RPC à six paramètres. La proposition SQL correspondante ajoute les colonnes de demande et conserve l’ancien RPC à un paramètre pour les anciens clients.
- Le formulaire de connexion propriétaire est générique ; le flux TOTP d’enrôlement, challenge, vérification et annulation est intégré à cette branche. Les sorties visibles de la console masquent l’adresse du propriétaire.
- Une proposition SQL séparée impose AAL2 au contrôle central propriétaire et masque côté serveur son adresse dans le journal d’audit.
- Deux suites de tests statiques ont été ajoutées à `npm test`.

**Validation ajoutée :** les deux propositions SQL ont maintenant été exécutées dans le test PostgreSQL 16 isolé de GitHub Actions. Les scénarios couvrent les demandes général/technique/mixte, le même cycle dans deux parcours, la configuration des classes/matières/filières, l’approbation, la compatibilité `schoolType`, le maintien de l’ancien parcours, les combinaisons invalides, les droits du nouveau RPC, l’exigence AAL2 et le masquage serveur de l’adresse dans le journal.

**Limite importante :** les deux fichiers SQL restent des propositions et ne sont pas des migrations appliquées en production. Aucun RPC, schéma, droit, facteur MFA, compte ou donnée de production n’a été modifié. Le parcours navigateur réel, l’enrôlement TOTP via Supabase Auth et la récupération du compte propriétaire en préproduction restent à effectuer.

## 1. Résumé

Les fondations existent déjà : comptes parents, liens parent-élève, comptes élèves, RPC de consultation, console propriétaire, annonces publiques, maintenance, appareils et journal d’audit. En revanche, l’existence des tables ou des fonctions ne signifie pas que tous les parcours sont terminés ni que leur sécurité fonctionnelle est homogène.

Les écarts prioritaires observés sont :
1. en production, le formulaire de demande ne recueille encore que le nom ; la PR #19 apporte le parcours guidé et les propositions SQL testées en PostgreSQL isolé, mais celles-ci ne sont pas encore appliquées en production ;
2. la liste des enfants du portail parent et la lecture des messages élève n’appliquent pas la même vérification d’abonnement que le dossier parent et le bulletin élève ;
3. les accusés de lecture sont inscrits dans le champ partagé `readAt` du document scolaire, et non dans un suivi par destinataire ;
4. les remarques pédagogiques et les avertissements disciplinaires sont encore stockés dans la même collection de messages ;
5. la console propriétaire ne possède pas encore de rubrique dédiée à un registre des versions/releases et à leur déploiement progressif ;
6. le code actuellement présent sur la branche par défaut contient encore une vérification/présentation de l’adresse propriétaire dans l’interface de connexion. La PR #19 intègre maintenant la correction de confidentialité et le parcours TOTP de la PR #6 dans son propre code. La proposition SQL d’enforcement AAL2 reste non appliquée ; les RPC de production ne sont donc pas encore renforcées par ce nouveau contrôle.

## 2. Demande d’établissement : parcours cloud et validation

### État vérifié

- Avant les changements de la PR #19, le formulaire ne demandait que le nom et envoyait des paramètres supplémentaires non pris en charge par le RPC en production. La branche PR #19 remplace ce formulaire par le parcours guidé décrit ci-dessus ; il ne sera pleinement opérationnel qu’après validation et application contrôlée de la proposition SQL.
- Le navigateur appelle `edukongo_request_school(p_name text)`.
- Le RPC valide le compte e-mail confirmé et le nom, puis insère seulement `name` et `requester` dans `edukongo_school_requests`.
- La table `edukongo_school_requests` contient actuellement : `id`, `name`, `requester`, `status`, `school_id`, `created_at`, `reviewed_at`.
- Le RPC `edukongo_review_school(p_request uuid, p_approve boolean)` crée une école avec un dossier JSON initial minimal et attribue le demandeur comme administrateur initial. Il ne copie aucun secteur ni cycle.
- La PR #18 documente maintenant les pages dédiées et le modèle distinct `education_sector`, `general_cycles`, `technical_cycles`, mais reste documentaire.

### Conséquence

Les choix général/technique/mixte et primaire/collège/lycée ne sont pas encore présents dans le véritable parcours de demande et d’approbation. Il faut construire les pages et modifier de façon additive le stockage et les RPC, après tests isolés. Ne pas supposer qu’un champ ajouté seulement au navigateur sera conservé par la validation propriétaire.

### Implémentation requise

1. Ajouter les pages conditionnelles décrites dans la PR #18 : secteur, cycles, parcours général, parcours technique, pages par cycle réellement proposé, récapitulatif.
2. Enregistrer les choix dans la demande cloud et le brouillon hors ligne.
3. Afficher les mêmes choix dans la console propriétaire avant approbation.
4. Faire copier exactement les choix approuvés dans la configuration initiale de l’école.
5. Garder les demandes et écoles historiques intactes ; aucune classification automatique des dossiers existants.
6. Ajouter des tests pour chaque combinaison valide, les valeurs invalides, le refus de cycles incompatibles, le retour arrière, le hors-ligne et l’approbation.

## 3. Portail parent

### Fondations confirmées

Les tables `edukongo_parent_accounts` et `edukongo_parent_student_links` existent. Le portail web utilise `edukongo_parent_portal_children()` pour afficher le choix des enfants, puis `edukongo_parent_dossier(p_school_id, p_student_id, p_term)` pour ouvrir le dossier.

Le contrôle d’accès du dossier vérifie le compte parent actif, le lien actif vers le bon élève et le bon établissement. Le dossier parent applique aussi `edukongo_school_access_check` avant de lire les données.

### Écarts et risques à traiter

- `edukongo_parent_portal_children()` vérifie le compte parent et le lien, mais ne vérifie pas l’accès/abonnement de chaque établissement avant de renvoyer le nom de l’école et les informations minimales de l’enfant. Une fonction plus ancienne, `edukongo_parent_children()`, effectue ce contrôle, mais le navigateur actuel appelle `edukongo_parent_portal_children()`.
- `edukongo_parent_dossier()` utilise `SELECT ... FOR UPDATE` et modifie le JSON de l’école pour inscrire les lectures. Une fonction appelée pour consulter un dossier effectue donc aussi une écriture et prend un verrou sur le dossier scolaire.
- Le champ `readAt` est stocké sur le message partagé. Il ne permet pas de distinguer proprement quel parent/tuteur a lu le message lorsque plusieurs responsables sont associés au même élève.
- Le dossier parent renvoie des éléments d’incidents et des messages qui regroupent plusieurs types. Il faut vérifier précisément les catégories visibles au parent et ne pas confondre remarque pédagogique, suivi factuel et procédure disciplinaire officielle.
- La révocation d’un lien parent-élève doit être effective immédiatement pour toutes les fonctions de lecture et les éventuelles pièces jointes/exportations.

### Cible

- Liste des enfants limitée aux liens actifs et aux établissements autorisés.
- Dossier limité aux seuls enfants liés, sans données d’un autre élève.
- Accès aux bulletins uniquement après publication par l’établissement et selon ses règles.
- Historique des remarques pédagogiques distinct des alertes de suivi et des actes disciplinaires officiels.
- Accusé de lecture par destinataire, message et horodatage, sans écraser la lecture d’un autre parent.
- Demandes de correction/justification possibles, sans permettre au parent de modifier les notes, présences ou décisions.
- Révocation du lien vérifiée sur chaque RPC, fichier, export et notification.

## 4. Portail élève

### Fondations confirmées

- `edukongo_student_accounts` existe et associe un compte Auth à un `school_id` et à un `student_id`.
- `edukongo_student_bulletin_base()` vérifie un compte élève actif, applique le contrôle d’abonnement, récupère l’élève associé et limite les notes à son identifiant.
- Le navigateur utilise `edukongo_student_bulletin()` pour le relevé et `edukongo_student_messages()` pour les messages.

### Écarts et risques à traiter

- `edukongo_student_messages()` vérifie le compte élève actif et filtre les messages par son `student_id`, mais n’appelle pas `edukongo_school_access_check`, contrairement au bulletin.
- La lecture des messages modifie `edukongo_schools.data` et incrémente la version du document scolaire. La lecture d’un message ne devrait pas provoquer une réécriture globale du document pédagogique.
- La fonction de bulletin récupère le compte élève par `user_id` sans démontrer dans ce contrôle qu’une seule ligne active peut exister pour un utilisateur. Vérifier les contraintes d’unicité et faire échouer de façon sûre les cas ambigus.
- Le portail doit afficher uniquement les informations de l’élève connecté et les contenus publiés ; les données internes, notes non publiées et dossiers d’autres élèves doivent rester inaccessibles.

## 5. Remarques aux parents et notifications

Le code de l’établissement enregistre les messages dans `parentMessages`. Les types proposés comprennent notamment observation pédagogique, encouragement, résultats, absence/retard, comportement, convocation et avertissement disciplinaire. Le texte affiché après enregistrement indique que la notification parent reste « à publier ».

Le portail parent lit ensuite ces messages dans le dossier. Cela constitue une consultation lors de l’ouverture du portail, mais ne prouve pas qu’une notification push, e-mail ou SMS a été envoyée.

À construire :
- catégories séparées et droits distincts pour remarque pédagogique, alerte factuelle et acte disciplinaire officiel ;
- état de publication et canal de notification explicites ;
- accusés de lecture individuels par parent/tuteur ;
- historique non destructif, auteur, date, établissement et référence de l’élève ;
- aucun avertissement disciplinaire ni proposition d’exclusion ne doit être présenté comme une décision finale sans validation de l’autorité compétente.

## 6. Console propriétaire et mises à jour de la plateforme

### Fonctions déjà visibles dans le code

La console propriétaire comporte les rubriques suivantes : vue générale, écoles et demandes, abonnements, paiements MTN, messages aux établissements, maintenance, appareils et synchronisation, sécurité et journal.

Les tables/RPC associées incluent notamment les annonces, la maintenance, les appareils, les contrôles d’école, les plans, les journaux et les fonctions de contrôle propriétaire.

### Écarts vérifiés

- Il n’existe pas encore de rubrique dédiée « Versions et mises à jour » dans les onglets actuels de la console.
- Les annonces peuvent cibler `all`, `directors` ou `students` et peuvent être marquées `is_update_alert`. Une annonce de mise à jour n’est toutefois pas un registre de versions, une vérification de compatibilité ou un système de déploiement.
- Le suivi des appareils est facultatif côté interface : si la RPC échoue, le tableau peut être indisponible. Ne pas présenter cette fonction comme une télémétrie complète.
- Les informations de dernière synchronisation ne doivent être considérées comme fiables que si les clients envoient effectivement des signaux valides et authentifiés.

### Cible du module de versions

Créer dans l’espace propriétaire uniquement une page « Versions et mises à jour » comprenant :
- registre des versions publiées, brouillons et versions retirées ;
- notes de version, date, canal, compatibilité, version minimale et recommandée ;
- état de validation et résultats de tests/staging ;
- approbation propriétaire renforcée avant publication ;
- annonce aux écoles, parents ou élèves selon le public concerné ;
- déploiement progressif par canal ou groupe d’établissements ;
- suivi réel des clients ayant reçu, installé ou échoué à installer la mise à jour, seulement si une télémétrie fiable existe ;
- procédure d’incident, suspension du déploiement et retour arrière ;
- audit de chaque action et auteur.

Une mise à jour ne doit jamais effacer une saisie locale non synchronisée ni bloquer l’accès à la récupération des données. La version disponible, la version recommandée et la version minimale doivent être clairement distinguées.

## 7. Confidentialité du compte propriétaire

L’interface présente actuellement dans la branche par défaut contient une constante d’adresse propriétaire, une comparaison d’adresse dans le formulaire de connexion et des messages qui révèlent cette adresse. Cela contredit la demande explicite de ne montrer aucun indice sur l’identifiant ou le mot de passe propriétaire.

La PR #6 prépare déjà une correction plus complète : formulaire générique, contrôle des droits côté serveur, MFA TOTP, masquage des journaux et tests. Elle n’est pas intégrée à la branche de la PR #18. Il faut intégrer et tester cette correction dans la pile de travail avant la prochaine mise en production. Ne pas appliquer l’enforcement MFA en production tant que l’enrôlement et la récupération du facteur ne sont pas testés en préproduction.

## 8. État de sécurité Supabase observé

L’inventaire en lecture seule confirme RLS activé sur les tables examinées : comptes parents, liens parent-élève, comptes élèves, tables propriétaire, annonces, journal, appareils, maintenance, demandes d’école et écoles. Les tables examinées n’ont pas FORCE ROW LEVEL SECURITY.

Dans les politiques retournées pour cet ensemble, seules les politiques directes de lecture/mise à jour de `edukongo_schools` sont présentes. Plusieurs fonctions `SECURITY DEFINER` ont un droit EXECUTE accordé à `authenticated`, et la fonction d’annonces publiques est également exécutable par `anon`. Il faut donc auditer chaque RPC comme une frontière d’autorisation : RLS activé sur les tables ne suffit pas à protéger les fonctions privilégiées.

Aucune modification n’a été faite sur les droits, les politiques, les fonctions ou les données de production. Les fonctions `SECURITY DEFINER` ne doivent pas être modifiées sans revue de leurs contrôles d’identité, de leurs paramètres, de leur `search_path`, de leurs grants et de tests négatifs.

## 9. Ordre d’exécution recommandé

1. Intégrer la confidentialité du compte propriétaire et le parcours MFA de la PR #6 dans la pile de branches qui mène à la PR #18, sans écraser les changements académiques ultérieurs.
2. Construire le parcours d’inscription par pages et le stockage secteur/parcours, puis tester demande et approbation dans PostgreSQL isolé.
3. Harmoniser les contrôles d’abonnement sur les RPC parent/élève, en vérifiant la révocation et les accès multi-enfants.
4. Remplacer les accusés de lecture partagés par un suivi individuel par destinataire, sans réécrire tout le dossier scolaire pour une simple lecture.
5. Séparer les remarques pédagogiques, les alertes et les procédures disciplinaires.
6. Ajouter le module propriétaire de versions/mises à jour après audit de la stratégie de cache/PWA, du Worker et des clients existants.
7. Exécuter les tests automatisés, tests SQL isolés, revue RLS/grants, puis une vraie recette navigateur et mobile avant toute fusion ou mise en production.

## 10. Limites de cette vérification

Cet audit s’appuie sur le code du dépôt et des requêtes de catalogue SQL en lecture seule. Il ne constitue pas une recette réelle avec des comptes parent, élève et propriétaire, et ne prouve pas le comportement d’un appareil mobile hors ligne. Aucune donnée de production n’a été modifiée, aucune migration n’a été appliquée et aucun déploiement n’a été effectué.
