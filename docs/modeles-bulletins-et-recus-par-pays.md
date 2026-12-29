# Référentiel de conception — bulletins scolaires et reçus de paiement

Date de recherche : 29 décembre 2026  
Périmètre : documents scolaires et financiers générés par EduKongo.  
Statut : spécification de conception fondée sur des exemples consultables ; ce document ne prétend pas homologuer les modèles ni remplacer les textes ministériels et comptables applicables.

## 1. Principes de conception

1. Un modèle n'est jamais déclaré « officiel » parce qu'il ressemble à un document trouvé en ligne. Distinguer : modèle ministériel authentifié, document institutionnel public, exemple d'établissement, spécimen tiers.
2. Le pays, le sous-système, le secteur (général, technique/professionnel, mixte), le cycle, la classe, la période et l'année scolaire déterminent le modèle proposé.
3. L'établissement garde la possibilité de personnaliser son identité visuelle et les champs non réglementés, sans pouvoir modifier les résultats calculés après validation sans trace d'audit.
4. Ne jamais appliquer automatiquement à un pays les coefficients, seuils, mentions, périodes, décisions ou rubriques d'un autre pays.
5. Les données historiques et les documents déjà émis sont conservés. Une correction produit une nouvelle version ou un document rectificatif lié à l'original.
6. Les PDF EduKongo sont des documents générés par l'établissement. Ils ne doivent pas être présentés comme des documents ministériels certifiés ou homologués sans validation/autorisation expresse de l'autorité compétente.

## 2. Enseignements tirés des sources consultées

### République du Congo (Congo-Brazzaville)

- Le guide utilisateur CongoEdu présente un bulletin imprimable intitulé « Bulletin des notes du 1er trimestre », avec année scolaire, niveau, identité de l'élève, tableau des matières, moyenne de classe, note de composition, moyenne générale par matière, coefficient, moyenne pondérée, total général, moyenne générale, rang et signature du directeur.
- Le même guide décrit un module de frais scolaires qui gère les frais d'inscription, l'écolage, d'autres frais périodiques, les paiements et les statistiques.
- Le portail officiel MEPPSA propose des demandes d'attestation de scolarité, de relevé de notes et de certificat de réussite ; son portail e-services mentionne le suivi des bulletins et résultats par les parents.
- Ces sources justifient une structure de bulletin détaillée et des espaces documentaires séparés. Elles ne suffisent pas à prouver qu'un gabarit PDF précis est un formulaire ministériel obligatoire.

Sources :
- Guide utilisateur CongoEdu (exemple logiciel, pages autour du module Frais scolaires et du bulletin) : https://www.congoedusoft.cg/congoedu/inscriptions/User_guide.pdf
- MEPPSA — documents administratifs : https://www.meppsa.cg/e-services/documents
- MEPPSA — e-services : https://www.meppsa.cg/e-services

### République démocratique du Congo (RDC)

- Le ministère indique que les bulletins définitifs officiels relèvent de sa compétence et qu'ils comportent des dispositifs de sécurité destinés à garantir leur authenticité. Un PDF généré par EduKongo ne doit donc pas être étiqueté « bulletin officiel du ministère ».
- Un carnet de reçu d'établissement consultable à Kolwezi comporte notamment devise (CDF/USD), numéro de reçu, classe, identité du payeur, montant en chiffres, somme en lettres, motif, date, sceau et signature. C'est un exemple d'établissement, pas un formulaire national certifié.

Sources :
- MINEDU-NC, communiqué du 10 juillet 2025 : https://edu-nc.gouv.cd/communiques/clarifications-et-assurances-du-ministere-de-leducation-nationale-et-nouvelle-citoyennete-concernant-la-production-des-bulletins-scolaires
- Exemple de carnet de reçu du Collège La Sagesse (Scribd, spécimen d'établissement) : https://fr.scribd.com/document/737286917/carnet-recu-la-sagesse

### Côte d'Ivoire

- Un reçu de préinscription 2024-2025 consultable montre un format administratif numérique avec année scolaire, numéro de reçu, matricule, identité de l'élève, établissement, type d'enseignement, code établissement, direction régionale, montant payé, date, référence de transaction et statut d'affectation.
- Ce reçu correspond à une opération précise de préinscription en ligne ; ne pas le confondre avec le reçu de caisse des frais de scolarité ordinaires.

Sources :
- Exemple de reçu de paiement de préinscription 2024-2025 (Scribd, copie d'un document administratif) : https://fr.scribd.com/document/787243663/Recu-de-Paiement-Il-2024-2025
- Autre copie du même type de reçu : https://www.scribd.com/document/763567914/Recu-de-Paiement-Il-2024-2025

### Sénégal

- Le guide PLANETE Élève 2026-2027 décrit des moyennes par discipline et par semestre, ainsi que des bulletins semestriels téléchargeables en PDF après publication par l'établissement.
- Il s'agit d'une preuve de parcours numérique et de disponibilité de bulletins semestriels ; les règles de calcul détaillées doivent être confirmées dans les textes et référentiels sénégalais applicables.

Source :
- Guide officiel PLANETE Élève, section « Résultats scolaires » : https://senprof2.education.sn/Encadreurs/Guides/Guide_PLANETE_Eleve_Web_SIMEN_2026_2027_FINAL.pdf

### Cameroun

- Un document d'établissement consulté pour 2026-2027 présente des frais par tranches, un total annuel et des modes de versement en banque. Il illustre l'importance de pouvoir configurer un échéancier et plusieurs échéances, mais n'est pas un modèle national de reçu.
- Les modèles de bulletin et les mentions propres aux sous-systèmes francophone et anglophone doivent être recherchés séparément auprès des autorités camerounaises avant toute préconfiguration.

Source :
- Exemple de fiche d'inscription/frais d'un établissement camerounais : https://centre-educatif.org/userfiles/files/fiche%20INSCRIPTION%20Primaire%202026%202027.pdf

## 3. Modèle fonctionnel de bulletin EduKongo

### En-tête configurable

- pays et autorité éducative de référence (libellé informatif, non présenté comme approbation) ;
- nom, logo, adresse et contacts de l'établissement ;
- identifiants administratifs de l'établissement, uniquement s'ils sont renseignés et vérifiés ;
- année scolaire, période, cycle, secteur, série/option, classe et groupe.

### Identité de l'élève

- nom et prénoms, matricule interne, date de naissance si l'établissement l'utilise ;
- classe et groupe pour la période ;
- responsable légal uniquement si nécessaire au modèle retenu.

### Tableau des résultats

Colonnes configurables selon le référentiel : matière/discipline, notes d'évaluation, moyenne de classe, composition/examen, moyenne de période, coefficient, moyenne pondérée, appréciation et enseignant.

Ne pas imposer partout le schéma « trois devoirs + une composition » : il peut être proposé comme configuration, mais la formule et le nombre d'évaluations doivent rester réglables par pays, niveau, discipline et établissement.

### Synthèse et validation

- total des coefficients et total pondéré, uniquement si ces notions sont utilisées ;
- moyenne générale, rang (seulement si calculé sur une population définie), absences/retards si le système les prévoit ;
- appréciations des enseignants et appréciation générale ;
- décision du conseil saisie et validée par l'autorité scolaire compétente. Aucune moyenne ne doit déclencher seule une décision de passage ou de redoublement ;
- signatures prévues par le modèle, date de publication et identifiant/version du document.

### Paramètres de calcul obligatoirement explicites

- échelle de notation ;
- formule des moyennes et règle d'arrondi ;
- coefficients par matière/classe/série ;
- pondération des évaluations ;
- règles d'absence, de dispense et de note manquante ;
- méthode de classement et périmètre du rang ;
- règles de mention et seuils, seulement lorsqu'une source nationale ou une configuration autorisée les justifie.

Une donnée manquante ne doit jamais être convertie silencieusement en zéro. Une période incomplète doit être signalée comme telle.

## 4. Modèle fonctionnel de reçu et de quittance

### Reçu individuel

- identité et coordonnées de l'établissement ;
- numéro de reçu séquentiel et unique dans le périmètre défini ;
- date et heure d'enregistrement ;
- identité du payeur et lien avec l'élève bénéficiaire ;
- nom/matricule de l'élève, classe et année scolaire ;
- détail des frais réglés (libellé, échéance, montant) ;
- montant reçu en chiffres et en lettres, devise ;
- mode de paiement (espèces, Mobile Money, virement, carte ou autre moyen activé) ;
- référence de transaction lorsqu'elle existe ;
- agent de caisse ou utilisateur ayant enregistré le paiement ;
- signature/cachet si le processus papier de l'établissement l'exige.

### Paiement partiel et solde

Afficher séparément : montant exigible, montant payé avant l'opération, montant de cette opération, cumul payé, remise/avoir autorisé et solde restant. Le reçu prouve uniquement le montant effectivement encaissé ou confirmé ; il ne doit pas indiquer « payé intégralement » si un solde subsiste.

### Quittance

La quittance est émise lorsque l'obligation ou l'échéance correspondante est soldée. Elle référence les paiements qui l'ont constituée. Ne pas assimiler automatiquement chaque reçu partiel à une quittance de solde.

### Sécurité et piste d'audit

- numéro attribué côté serveur ou par mécanisme transactionnel fiable, jamais uniquement dans le navigateur ;
- protection contre double soumission et double comptabilisation ;
- rapprochement des transactions Mobile Money/virement avant confirmation ;
- aucun effacement silencieux d'un paiement ou d'un reçu émis ;
- annulation avec motif, auteur, horodatage et référence au document initial ;
- correction par écriture compensatrice ou reçu rectificatif, sans réécrire l'historique ;
- journal d'audit et permissions séparées pour encaisser, annuler, rembourser et consulter ;
- export/impression A4 et thermique ;
- archivage du PDF émis et de ses données de génération.

Les mentions légales, numéros d'identification, séquences et obligations de conservation doivent être validés pays par pays. Ne pas présumer qu'une seule règle OHADA ou un modèle comptable tiers couvre tous les cas et tous les établissements.

## 5. Architecture cible

- Catalogue de gabarits versionnés par pays, système éducatif, secteur, cycle et période.
- Catalogue distinct des règles de calcul ; un gabarit visuel ne définit pas à lui seul la formule académique.
- Paramètres de l'établissement et personnalisations conservés séparément du gabarit national.
- Données de bulletin figées à la publication ; toute réédition indique sa version et son motif.
- Registre de paiements append-only, avec reçus et annulations référencés.
- Documents liés à l'établissement, à l'élève, à l'année scolaire et à l'opération comptable.
- Génération PDF déterministe, avec numéro de version du gabarit et horodatage.
- Fonctionnement multi-écoles : aucune séquence, donnée ou recherche ne doit traverser les établissements.
- Compatibilité hors ligne : un paiement saisi hors ligne reste « en attente de synchronisation/confirmation » et ne doit pas être présenté comme définitivement encaissé avant validation serveur.

## 6. Plan de réalisation et critères d'acceptation

1. Inventorier les modules bulletins, notes, frais, paiements, rôles et stockage déjà présents avant de modifier l'application.
2. Cartographier les champs existants et leurs règles de synchronisation ; préserver les dossiers historiques et les identifiants.
3. Ajouter les tests de calcul académique, d'absence de décision automatique, de séquences de reçus, de paiements partiels, de doublons, d'annulation auditée et d'isolation multi-écoles.
4. Concevoir les gabarits PDF sans changer les données de production.
5. Faire relire les modèles pays par pays et signaler clairement les champs non confirmés.
6. Exécuter les contrôles CI, vérifier les rendus PDF, puis faire une recette navigateur/mobile et multi-comptes.
7. Ne pas déployer ni appliquer de migration de production avant revue des schémas, politiques RLS, droits serveur, migrations et tests isolés.

## 7. Limites documentaires

Les sources ci-dessus sont des exemples et guides consultables, de niveaux d'autorité différents. Elles servent à identifier des structures et des parcours, pas à certifier un modèle réglementaire. La recherche doit être complétée auprès des ministères et directions compétentes pour chaque pays, notamment pour les bulletins officiels, les règles de calcul, les mentions obligatoires, les signatures et les reçus comptables.
