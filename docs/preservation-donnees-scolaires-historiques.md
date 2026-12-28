# Préserver les données scolaires historiques — audit de compatibilité

> Conception et audit de compatibilité uniquement. Aucun changement de schéma, aucune migration, aucune correction de donnée et aucun déploiement n'est inclus dans cette PR.

## 1. Constat vérifié sur le modèle actuel

L'établissement est actuellement stocké dans `edukongo_schools.data` sous forme JSONB. Les sections utilisées comprennent notamment `students`, `grades`, `attendance`, `subjectAttendance`, `schoolProfile`, `teachers`, `payments`, `events` et `incidents`.

Les enregistrements élève actuels exposent les clés `id`, `name`, `cls`, `potential`, `remark` et les métadonnées de remarque. Les enregistrements de notes utilisent `sid`, `subject`, `term`, `note` et `coef`. Les données plus anciennes ne contiennent pas nécessairement une année scolaire explicite.

L'audit agrégé en lecture seule de la base connectée a relevé des notes historiques sans champ `academicYear` et des dossiers élèves sans tableau d'historique de classe. Ces observations ne permettent pas de déduire l'année d'origine, la date de chaque note, ni une décision de passage. Aucune valeur personnelle n'est reproduite ici.

## 2. Règle absolue pour les données anciennes

- Ne jamais affecter automatiquement l'année scolaire courante à une note qui n'a pas d'année.
- Ne jamais reconstruire une ancienne classe, un passage ou un redoublement à partir de la classe actuelle ou d'une moyenne.
- Afficher ces éléments comme **année non renseignée / historique à vérifier**, sans les mélanger aux résultats d'une année certifiée.
- Conserver la valeur originale et sa provenance. Une correction manuelle doit être explicite, motivée, attribuée à un utilisateur autorisé et auditée.
- Ne pas supprimer les anciens champs ni remplacer les identifiants élèves lors d'une évolution du modèle.

## 3. Modèle cible proposé — à valider avant toute migration

### Années scolaires
Un registre d'années par établissement : identifiant, libellé, dates configurables, pays/régime, cycle, statut (préparation, ouvert, pré-délibération, délibération, clôturé), version et horodatages. Les dates ne déclenchent jamais seules une clôture.

### Inscriptions annuelles
Une inscription distincte par élève et année : identifiant d'inscription, identifiant stable de l'élève, année, classe, série/groupe, statut et dates d'effet. Une contrainte unique doit empêcher deux inscriptions actives contradictoires dans le même établissement et la même année, tout en permettant les transferts documentés.

### Historique du parcours
Un journal append-only des événements du parcours : inscription, changement de classe, transfert, décision de passage, redoublement, orientation, sortie et correction. Chaque événement conserve l'année, l'ancienne et la nouvelle situation, l'auteur, l'autorité de validation, le motif et la date. Le journal n'est pas un simple champ éditable dans le profil élève.

### Évaluations et bulletins
Toute évaluation doit être rattachée explicitement à l'inscription annuelle ou à une année validée. Les notes historiques sans année restent dans un compartiment legacy non attribué tant qu'une preuve fiable n'existe pas. Le bulletin publié conserve sa version et sa date de publication.

### Conseils et décisions
Les conseils, convocations, participants, présences, quorum, propositions, votes, procès-verbaux et décisions sont liés à l'année et aux inscriptions concernées. La décision validée est distincte de la moyenne calculée. Les rectifications après clôture sont des événements audités, jamais des modifications silencieuses.

## 4. Règles de progression des élèves

- **Admis / passant :** conserver le même identifiant élève ; créer une nouvelle inscription dans la classe suivante seulement après décision validée.
- **Redoublant :** conserver le même identifiant élève ; créer une nouvelle inscription dans la même classe pour la nouvelle année. Ne pas recopier ni écraser les anciennes notes.
- **Orienté :** conserver la décision, la destination et son motif ; nouvelle inscription selon le parcours choisi.
- **Transféré / sorti :** conserver le dossier historique ; clôturer l'inscription locale avec motif et date, sans effacer le profil.
- **Décision en attente / contestée :** aucune nouvelle inscription automatique ni déplacement de classe.
- **Terminale, fin de cycle et formation technique/professionnelle :** utiliser des transitions configurées selon le cycle, les examens et le cadre juridique applicables, pas une règle générique de classe suivante.

## 5. Compatibilité avec le code existant

La branche de travail de la PR #8 ajoute un sélecteur d'année dans la saisie des notes et filtre lecture/modification/enregistrement sur l'année sélectionnée. Les données legacy sans `academicYear` doivent rester séparées et visibles sous une catégorie dédiée. Avant d'introduire un stockage relationnel, inventorier tous les consommateurs du JSONB : synchronisation hors ligne, exports, bulletins, recherche, comptes élèves/parents, historique et sauvegardes.

Les changements futurs devront préserver les signatures RPC déjà utilisées ou fournir une transition compatible. Les autorisations doivent être vérifiées côté serveur, par établissement, inscription, année, rôle effectif et délégation ; les restrictions d'interface ne sont pas une frontière de sécurité.

## 6. Plan de tests isolés obligatoire

1. Note legacy sans année : jamais affichée comme note de l'année courante.
2. Note avec année : isolée de toutes les autres années à la lecture et à l'édition.
3. Élève passant : identifiant stable, nouvelle inscription, ancien bulletin inchangé.
4. Élève redoublant : même identifiant, nouvelle inscription dans la même classe, aucune note écrasée.
5. Élève transféré : dossier conservé et accès limité selon la politique de l'établissement.
6. Décision non validée, conseil sans quorum ou dossier incomplet : aucune progression.
7. Deux validations concurrentes : une seule transition atomique.
8. Correction post-clôture : motif, auteur, approbateur, avant/après et date conservés.
9. Personnel d'un autre établissement, rôle révoqué ou enseignant hors affectation : refus serveur.
10. Ancien client hors ligne : conflit détecté, pas de réécriture silencieuse.

Tous ces tests doivent s'exécuter dans une base PostgreSQL jetable. Aucune donnée de production ne doit être utilisée comme fixture de test.

## 7. Conditions avant implémentation

- Faire approuver le modèle par les référentiels juridiques du pays et du type d'établissement.
- Définir les règles de conservation, rectification, export et accès des parents/élèves.
- Documenter une stratégie de migration progressive avec sauvegarde et retour arrière.
- Définir la correspondance des données legacy sans inventer d'année.
- Découper les RPC par domaine, vérifier RLS/GRANT et tester les anciennes versions du client.
- Effectuer une recette réelle sur navigateur et mobile, puis staging avant toute production.

## 8. Portée

Cette PR est documentaire. Elle ne change ni les données, ni les rôles, ni les tables, ni les RPC, ni les bulletins, ni le Worker. Elle ne constitue pas une validation fonctionnelle de l'application.
