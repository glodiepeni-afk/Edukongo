# Fin d'année scolaire — spécification fonctionnelle et contrôles préalables

> Statut : conception uniquement. Aucun changement de schéma, de droits, de données ni de production. Cette spécification ne transforme pas les propositions pédagogiques en décisions automatiques.

## 1. Constat sur l'existant

- Le dossier longitudinal et les notes par année sont présents dans la branche de travail de la PR #8.
- Le code actuel ne contient pas encore de workflow explicite de conseil de classe, de délibération, de passage/redoublement, ni de clôture d'année.
- La fonction SQL proposée `edukongo_staff_read` renvoie encore une vue très large aux profils Promoteur et Directeur ; `edukongo_staff_write` leur permet aussi d'écrire notes et paiements. Cela ne correspond pas automatiquement au principe métier documenté dans le référentiel : les titres ne suffisent pas à prouver une délégation pédagogique ou financière.
- Le compte administrateur initial de l'établissement est techniquement distinct des fonctions professionnelles. Il ne faut pas confondre cet administrateur d'établissement avec le propriétaire de la plateforme.
- La matrice d'accès existante et l'interface doivent être réconciliées avant tout élargissement ou retrait de droits. Une correction SQL isolée pourrait bloquer des écrans ou laisser des appels API trop permissifs.

## 2. Cycle de vie proposé

États d'une année scolaire :
1. **Préparation** — année créée, calendrier, périodes, classes et règles locales configurés.
2. **En cours** — inscriptions, affectations, présences, évaluations et bulletins.
3. **Pré-délibération** — saisies verrouillables, contrôles de complétude, anomalies à corriger.
4. **Conseils planifiés** — conseils des maîtres/professeurs et conseils de classe, convocations et participants.
5. **Délibération** — propositions individuelles, échanges et décisions selon les compétences applicables.
6. **Validation** — procès-verbal, quorum si requis, signatures/approbations attendues, décisions motivées.
7. **Clôturée** — année archivée en lecture seule ; ouverture de l'année suivante séparée.
8. **Rectification contrôlée** — exception après clôture, avec motif, auteur, approbateur, avant/après et horodatage ; aucune réécriture silencieuse.

Les transitions doivent être explicites, autorisées côté serveur et journalisées. Une année ne doit jamais être clôturée simplement parce que la date de fin est atteinte.

## 3. Dossier de délibération par élève

Pour chaque élève, conserver :
- identifiant stable de l'élève et établissement ;
- année scolaire et classe concernées ;
- résultats par matière/période, coefficients et éventuels examens ;
- assiduité, absences et retards selon les données disponibles ;
- décision : passage, redoublement, orientation, ajournement ou autre valeur autorisée par le cadre local ;
- motif écrit et éléments examinés ;
- organe compétent, date de séance, participants, quorum lorsque requis ;
- auteur de la proposition, auteur de la décision et validation ;
- référence du procès-verbal et version du bulletin publié.

Les données sources (notes, absences, bulletins, décision) ne doivent pas être écrasées par une simple modification de classe. L'historique doit rester consultable même après départ de l'élève.

## 4. Règles métier et absence d'automatisme abusif

- Ne pas imposer un seuil universel de moyenne, de passage ou de redoublement.
- Paramétrer par pays, régime, cycle, classe, année et établissement : périodes, coefficients, matières, examens, règles de compensation et seuils, seulement après validation locale.
- Une moyenne calculée est un indicateur ; elle ne vaut pas décision de conseil.
- Un passage/redoublement est une décision formelle et ne doit pas être déduit automatiquement d'une moyenne.
- Une décision manquante, contestée ou incomplète doit rester en attente et ne pas déplacer l'élève.
- Les redoublants conservent le même identifiant élève et tout leur historique ; seule une nouvelle inscription de classe/année est ajoutée.
- Les élèves admis passent dans la classe suivante uniquement après validation et selon la structure du cycle ; les classes terminales ou orientations particulières exigent une règle explicite.
- Les corrections postérieures à la clôture sont des événements append-only ou protégés, avec traçabilité complète.

## 5. Répartition fonctionnelle proposée — à confirmer par les textes et mandats

| Acteur | Actions envisagées | Limites |
|---|---|---|
| Enseignant | Saisir/compléter les évaluations et observations dans ses affectations ; proposer un avis | Ne valide pas seul une décision finale ; pas de modification hors affectation |
| Directeur des études | Contrôler les dossiers, préparer les synthèses et convocations, soumettre les dossiers | Ne modifie pas les décisions déjà validées sans procédure |
| Conseil des maîtres/professeurs | Examiner les propositions relevant de sa compétence et consigner ses conclusions | Membres, quorum et règles selon textes applicables |
| Conseil de classe | Examiner les situations individuelles et produire la décision/proposition relevant de sa compétence | Procès-verbal, participants et motif obligatoires selon cadre applicable |
| Chef d'établissement | Organiser/piloter la procédure et faire exécuter les décisions selon ses attributions | Ne peut remplacer les délibérations requises |
| Promoteur / propriétaire | Gouvernance et suivi selon statuts/délégations | Aucun droit pédagogique automatique du seul fait du titre |
| Administrateur technique de l'établissement | Gestion du compte et des accès techniques autorisés | Ne doit pas obtenir automatiquement une autorité de délibération |
| Propriétaire de plateforme | Administration globale EduKongo | Autorité distincte des décisions scolaires |

Cette matrice est une base de conception et non une attribution juridique définitive. Les établissements privés, publics, techniques/professionnels et les autres pays doivent être examinés séparément.

## 6. Contrôles serveur indispensables avant implémentation

- Chaque RPC vérifie l'utilisateur, l'établissement, l'année, le rôle effectif, la délégation et l'état courant.
- Les écritures de notes, propositions, décisions, procès-verbaux et clôture sont atomiques.
- Verrouillage optimiste/versionnement pour empêcher deux clôtures concurrentes.
- Une décision validée n'est jamais supprimée ou remplacée sans procédure de rectification.
- Les accès aux notes et décisions sont limités au besoin fonctionnel ; les vues UI ne constituent pas une sécurité.
- Journal d'audit protégé contre les modifications ordinaires : acteur, date, action, objet, motif, état précédent et nouvel état.
- Vérifier les appels UI existants, anciennes signatures RPC, politiques RLS, droits GRANT/REVOKE, exports, bulletins et synchronisation hors ligne.
- Tests isolés : utilisateur d'un autre établissement, enseignant hors affectation, rôle révoqué, année clôturée, décision incomplète, quorum absent, double validation, conflit concurrent, correction motivée et conservation historique.
- Aucun test destructif sur la base de production.

## 7. Points bloquants identifiés à résoudre

1. La matrice SQL actuelle accorde des capacités très larges à Promoteur et Directeur ; le document de gouvernance demande de ne pas déduire les pouvoirs du seul intitulé.
2. Les vues et actions front-end doivent être comparées à chaque RPC réellement appelé, notamment pour la gestion du personnel, les paiements, les bulletins et les paramètres d'établissement.
3. Il faut définir les structures de classes et règles de passage propres aux cycles général, technique et professionnel ; ne pas appliquer automatiquement le modèle général.
4. Les décisions et procès-verbaux doivent être conçus à partir des textes en vigueur et du règlement de chaque établissement avant de créer des tables ou contraintes.
5. Les données anciennes sans année scolaire connue doivent rester explicitement non datées, sans affectation rétroactive inventée.

## 8. Sources et portée

Pour la République du Congo, voir le référentiel `docs/referentiel-droits-scolaires-congo.md` et les textes officiels qui y sont cités, notamment le décret n° 2020-556 et le décret n° 96-221. Le décret n° 2020-555 relatif à l'enseignement technique/professionnel doit faire l'objet d'une matrice distincte.

**Décision de sécurité :** tant que les points bloquants ne sont pas levés et testés sur une base isolée, aucune migration ni activation de clôture automatique ne doit être appliquée à la production.
