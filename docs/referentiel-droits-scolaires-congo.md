# Référentiel de travail — responsabilités scolaires et droits EduKongo

> Statut : analyse documentaire et proposition de paramétrage. Ce document ne remplace ni les textes officiels applicables, ni les actes de nomination, délégations, statuts de l'établissement ou décisions de ses organes. Aucun droit de production n'est modifié par ce document.

## 1. Périmètre juridique vérifié — République du Congo

### Enseignement préscolaire, primaire et secondaire général

Le décret n° 2020-556 du 15 octobre 2020, publié au Journal officiel n° 43-2020 du 29 octobre 2020, organise les organes délibérants et les équipes de maîtrise des établissements publics et privés concernés.

- Articles 3 à 4 : conseil d'administration, conseil de discipline, conseil des maîtres/professeurs, conseil de classe, assistés par une équipe de maîtrise.
- Articles 36 et 38 : le conseil des maîtres/professeurs examine les modalités d'admission, de passage, de redoublement, d'orientation et d'exclusion ; le conseil de classe examine notamment effectifs, présence, absence, retards et résultats.
- Articles 46 à 53 : équipe de maîtrise du préscolaire/primaire et fonctions du directeur, directeur adjoint et économe.
- Articles 54 à 61 : équipe de maîtrise du secondaire général et fonctions du chef d'établissement, directeur des études, surveillant général et économe/intendant.
- Articles 62 à 64 : dispositions de nomination et entrée en vigueur.

Le Journal officiel n° 9-2025, article 89, prévoit que le décret 2020-556 demeure applicable aux établissements privés concernés dans l'attente de la publication d'un décret fixant leurs attributions, organisation et fonctionnement. Cette disposition doit être recontrôlée avant toute évolution réglementaire ultérieure.

### Établissements privés et direction pédagogique

Le décret n° 96-221 du 13 mai 1996 encadre l'exercice privé de l'enseignement. Son article 11 prévoit que la direction pédagogique des établissements privés est assurée par des personnes ayant la qualité d'enseignant, d'inspecteur d'enseignement ou d'inspecteur d'administration de l'éducation nationale. Il faut donc distinguer le promoteur/propriétaire de la personne effectivement autorisée et désignée pour la direction pédagogique.

## 2. Traduction fonctionnelle prudente dans EduKongo

Les intitulés sont des fonctions professionnelles ; ils ne doivent pas, à eux seuls, conférer un accès technique illimité. L'accès réel dépend de l'établissement, du rôle attribué, des affectations, des délégations documentées et des autorisations serveur.

| Fonction | Domaine métier à prendre en charge | Limites de sécurité recommandées |
|---|---|---|
| Promoteur / propriétaire | Gouvernance, suivi de l'établissement, rapports et informations stratégiques selon statuts et délégations | Ne reçoit pas automatiquement le pouvoir de direction pédagogique, de signature des bulletins ou d'édition des notes. Distinguer propriétaire de l'administrateur technique de la plateforme. |
| Directeur / chef d'établissement | Pilotage administratif et pédagogique ; organisation des évaluations ; suivi des résultats ; dossiers des élèves ; rapports ; supervision financière et matérielle selon son mandat | Actions sensibles journalisées ; validation et délégation explicites ; séparation des fonctions comptables. |
| Proviseur | Même logique de chef d'établissement dans un lycée général, selon le décret et son acte de nomination | Ne pas appliquer le profil Proviseur à un personnel simplement intitulé ainsi sans rôle effectif et périmètre d'établissement. |
| Directeur des études | Programmes, classes, emplois du temps, évaluations, conseils de professeurs et de classe, analyse et publication des résultats, rapports pédagogiques | Pas d'accès automatique aux encaissements, comptes de paiement, paramètres de propriétaire ou secrets d'administration. |
| Surveillant général | Discipline, mouvement des élèves, présence/ponctualité, sécurité et hygiène scolaire, relation avec les parents, préparation/secrétariat des conseils de discipline | Consultation des résultats seulement si nécessaire et autorisée ; aucune modification des notes ou des bulletins. |
| Économe / intendant | Budget, fonds et valeurs, justificatifs, opérations comptables, patrimoine, inventaires et rapports financiers | Ne modifie pas les notes, décisions de passage ou dossiers pédagogiques. Les validations de paiement sensibles doivent être séparées si possible. |
| Enseignant / professeur principal | Saisie des notes et observations dans les classes/matières affectées ; suivi de présence et participation aux conseils | Accès limité aux classes/matières affectées ; aucune validation définitive de ses propres décisions de passage. |
| Secrétaire | Dossiers administratifs, inscriptions, courriers et documents autorisés | Pas de modification des notes ni de données financières sans fonction séparée. |

Les fonctions « censeur », « directeur adjoint », « surveillant », « secrétaire » ou « responsable informatique » doivent être rattachées à un mandat précis. Elles ne sont pas interchangeables avec les fonctions réglementaires ci-dessus.

## 3. Workflow de fin d'année à respecter

1. Les enseignants saisissent les évaluations et observations pour leurs affectations.
2. Le directeur des études prépare les bilans et rapports pédagogiques.
3. Le conseil des professeurs/maîtres examine les modalités d'admission, passage, redoublement, orientation et exclusion, selon les règles applicables.
4. Le conseil de classe examine les situations individuelles et produit une proposition ou décision documentée selon ses compétences.
5. Le chef d'établissement assure la présidence, la coordination et l'exécution des décisions dans le cadre de ses attributions.
6. EduKongo conserve les convocations, participants, quorum lorsque requis, procès-verbaux, décisions, motifs, date et auteur.
7. Après validation, une opération de clôture contrôlée archive l'année et prépare le changement de classe. Toute correction ultérieure exige une procédure de rectification auditée.

L'application ne doit pas inventer une règle universelle de moyenne minimale : seuils, coefficients, examens nationaux, compensation et modalités de passage doivent être configurables par pays, cycle, année et établissement, en conformité avec les textes et décisions applicables.

## 4. Matrice technique des autorisations

Chaque module devra distinguer au minimum les capacités suivantes :
- consulter ;
- créer/saisir ;
- modifier avant validation ;
- soumettre pour validation ;
- valider / publier ;
- rectifier après validation (procédure motivée et auditée) ;
- exporter / imprimer ;
- administrer les accès.

Principes obligatoires :
- refus par défaut pour toute fonction non reconnue ;
- contrôle serveur/RLS/RPC, jamais uniquement masquage de l'interface ;
- périmètre limité à l'établissement courant et, pour l'enseignant, aux affectations ;
- séparation des rôles professionnels et du rôle technique d'administration de plateforme ;
- aucune suppression silencieuse d'une note, d'un bulletin ou d'une décision validée ;
- journal d'audit append-only ou protégé, avec acteur, date, objet, action, motif et valeurs avant/après lorsque cela est approprié ;
- double validation pour opérations critiques configurées par l'établissement ;
- révocation immédiate des affectations et sessions lorsque le personnel quitte ses fonctions.

## 5. Points non encore déclarés conformes

- Les droits front-end existants sont une première matrice fonctionnelle, pas une certification juridique.
- Les titres professionnels ne prouvent pas à eux seuls la nomination, la délégation ou la qualité requise.
- Les établissements techniques/professionnels relèvent notamment du décret n° 2020-555 : une matrice distincte doit être examinée avant de réutiliser celle du général.
- Les règles de pays autres que la République du Congo exigent leurs propres textes officiels ; aucune matrice congolaise ne doit être exportée comme règle africaine universelle.
- La version et l'applicabilité des textes doivent être vérifiées périodiquement auprès du Journal officiel et des autorités compétentes.

## 6. Sources de référence

1. Journal officiel de la République du Congo, n° 43-2020, décret n° 2020-556 du 15 octobre 2020, notamment articles 3-4, 18-28, 29-45, 46-61 et 62-64 : https://sgg.cg/JO/2020/congo-jo-2020-43.pdf
2. Journal officiel de la République du Congo, n° 9-2025, article 89, maintien provisoire du décret 2020-556 pour les établissements privés : https://sgg.cg/JO/2025/congo-jo-2025-09.pdf
3. Décret n° 96-221 du 13 mai 1996, réglementation de l'exercice privé de l'enseignement, notamment article 11 : https://www.unicongo.cg/wp-content/uploads/2023/03/Decret-n%C2%B096-221-1996_Enseignement_Reglementation-de-l_exercice-prive-de-l_enseignement.pdf
4. UNESCO/GEM, profil Congo — leadership scolaire et synthèse des textes nationaux : https://gem-report-education-profiles.unesco.org/fr/afrique-sub-saharienne/congo/_leadership-scolaire.html
5. UNESCO Teacher Task Force, guide sur les responsabilités des chefs d'établissement et la gouvernance scolaire : https://teachertaskforce.org/sites/default/files/2025-01/TTP-UNESCO_TeacherPolicy_guide_web_EN.pdf

Dernière revue documentaire : 28 décembre 2026.
