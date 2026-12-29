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


## 8. Audit initial du code existant (branche main, 29 décembre 2026)

Lecture seule de `index.html` et des tests existants. Cet état décrit la branche `main` consultée ; il ne préjuge pas des modifications présentes dans les PR non fusionnées.

### Bulletins déjà présents

- Le module `Bulletins` produit un document imprimable par élève et par classe.
- Le tableau actuel présente les trois devoirs, la composition, une moyenne sur 20 et un coefficient.
- L'en-tête utilise le trimestre et l'année civile courante ; les paramètres nationaux, le cycle, le secteur, la série et les règles de calcul par pays ne sont pas encore pilotés par un catalogue de gabarits.
- Les mentions sont codées en dur (seuils 10/12/14/16) et le bulletin déduit actuellement une décision « admis(e) à l'étape suivante » ou « doit poursuivre ses efforts » à partir de la moyenne. Ce comportement ne doit pas être conservé : une décision de passage doit venir d'une délibération validée, jamais de la seule moyenne.
- Le rang est calculé à partir des élèves de la classe dont la moyenne est disponible ; le périmètre et les règles nationales de classement ne sont pas paramétrables.
- Les appréciations visibles et les signatures sont limitées à une appréciation générale, la direction et la prise de connaissance du parent.

### Reçus et paiements déjà présents

- Le module `Frais` permet de choisir une classe, un élève, un montant en FCFA, un motif et une pièce jointe, puis d'imprimer un reçu.
- Le reçu actuel porte un numéro formaté, le nom de l'élève, sa classe, le motif, le montant XAF et des zones de signature.
- Le modèle de paiement actuellement créé dans le navigateur contient essentiellement `id`, `no`, `sid`, `amount`, `motif`, `date` et `attachment`. Le payeur, le mode de paiement, la devise choisie, la référence de transaction et le montant en lettres ne sont pas saisis dans ce formulaire.
- Le numéro est calculé côté navigateur par le maximum local + 1. Lors d'une fusion de données synchronisées, des doublons de numéros peuvent être renumérotés localement. Ce mécanisme ne garantit donc pas une séquence comptable commune et stable entre plusieurs appareils.
- L'historique permet de consulter et imprimer les reçus, mais le flux consulté ne présente pas de procédure de remboursement/annulation auditée ni de quittance distincte pour solde intégral.
- Le calcul du reste à payer se base sur les paiements dont le motif contient « Scolarité » ; ce rapprochement textuel est fragile et ne remplace pas l'affectation structurée d'un paiement à une échéance ou à un frais.

### Conséquences avant toute implémentation

1. Conserver les anciens champs et les reçus historiques ; ajouter les nouvelles propriétés de manière facultative et rétrocompatible.
2. Ne pas renuméroter les reçus existants pendant une synchronisation. Prévoir une référence stable et une séquence autoritative côté serveur après audit du schéma et des RPC.
3. Séparer les statuts « saisi hors ligne », « synchronisé », « confirmé » et « annulé » ; un reçu provisoire hors ligne ne doit pas prétendre à une confirmation serveur.
4. Remplacer les décisions automatiques du bulletin par un état neutre « décision à statuer » tant qu'une décision formelle n'est pas enregistrée.
5. Paramétrer le pays, la période, les calculs, les coefficients, les mentions et les champs imprimés sans reclasser les établissements existants.
6. Avant d'écrire une migration, auditer les tables, JSONB, RPC, politiques RLS, droits et règles de synchronisation de production en lecture seule ; exécuter ensuite les migrations et tests sur une base isolée.

Fichiers consultés :
- `index.html` sur `main`, blob `9bcf30d6c3142c87f88f58297828868239ce0b1f` (sections `reports()`, `balances()`, `fees()`, fusion/synchronisation).
- `tests/sync.test.mjs` et `tests/navigation.test.mjs` sur `main` ; ils ne constituent pas encore une couverture métier des règles de bulletins et des reçus.


## 9. Audit Supabase en lecture seule (29 décembre 2026)

Projet consulté en lecture seule : `zuqaabqievjkjjquyjfj`. Aucune requête DDL/DML, migration, modification de politique ou écriture de donnée n'a été exécutée.

### Stockage et autorisations observés

- Les paiements scolaires ne disposent pas actuellement d'une table de caisse dédiée : ils sont stockés dans le tableau JSONB `payments` de `public.edukongo_schools.data`.
- La table `public.edukongo_schools` conserve aussi les élèves, notes et autres données de l'établissement dans son document JSONB ; elle possède un champ `version` utilisé pour le contrôle de concurrence.
- La RPC `public.edukongo_staff_write(p_school, p_version, p_patch)` autorise le rôle `Caissier` à écrire la clé `payments`. Elle vérifie l'identité connectée, l'appartenance du personnel à l'établissement, l'accès/abonnement, le type JSON attendu et la version de l'établissement.
- Cette RPC n'impose pas de schéma détaillé à chaque objet paiement, ni de numéro de reçu généré côté serveur. Le numéro local et la renumérotation pendant la fusion restent donc des risques de cohérence comptable.
- Les tables `edukongo_payment_orders` et `edukongo_manual_payment_requests` observées concernent le parcours d'abonnement/paiement de la plateforme EduKongo ; elles ne constituent pas le journal des frais de scolarité des élèves.
- Les politiques RLS visibles sur `edukongo_schools` limitent la lecture et la mise à jour aux administrateurs de l'établissement, avec contrôle d'accès de l'établissement. Les écritures du personnel passent par la RPC contrôlée.
- `edukongo_history` a RLS activé et aucune politique RLS listée. Il ne faut pas ajouter de politique large sans déterminer si l'accès doit rester exclusivement via fonctions privilégiées.

### Résultats de l'advisor Supabase — sécurité

L'advisor du projet a signalé, à la date de l'audit :
- 17 tables avec RLS activé mais sans politique déclarée ;
- 2 fonctions `SECURITY DEFINER` exécutables par `anon` : `edukongo_platform_maintenance_status()` et `edukongo_platform_public_announcements(text)` ;
- 47 fonctions `SECURITY DEFINER` exécutables par `authenticated` ;
- la protection des mots de passe compromis (HaveIBeenPwned) désactivée.

Ces alertes nécessitent une revue fonction par fonction : plusieurs RPC contrôlent déjà `auth.uid()`, l'appartenance à l'établissement ou le rôle dans leur corps. Il serait dangereux de révoquer en bloc les permissions ou d'ajouter des politiques génériques sans tests des parcours existants. Les deux fonctions accessibles à `anon` doivent être vérifiées pour confirmer que leur sortie est volontairement publique et ne révèle aucune donnée privée.

### Décision d'architecture pour les reçus scolaires

Ne pas transformer directement le tableau JSONB historique en une table relationnelle sans migration de reprise, rapprochement et période de coexistence. La voie cible à étudier est :
1. conserver les anciens paiements et leurs numéros exactement comme ils existent ;
2. ajouter un registre de caisse transactionnel par établissement, avec identifiant idempotent, séquence unique par établissement/année ou période comptable, statut, payeur, devise, mode et référence ;
3. créer le paiement et son numéro dans une transaction serveur, avec vérification du rôle et de l'établissement ;
4. synchroniser les paiements hors ligne comme « en attente », puis attribuer le numéro officiel seulement après acceptation serveur ;
5. représenter annulation/remboursement par des écritures liées à l'original, jamais par suppression ou renumérotation ;
6. maintenir un adaptateur de lecture pour les anciens paiements JSONB afin que les historiques et le portail parent restent accessibles pendant la transition.

Aucune table, fonction, politique RLS ou migration n'est créée par cette PR. Une migration de production est interdite tant que le scénario de reprise des données, les permissions et les tests multi-écoles ne sont pas validés sur un environnement isolé.


## 10. Compléments documentaires comparatifs

### Bulletin sénégalais : exemple réel publié sur le portail PLANETE

Un bulletin PDF accessible sur le domaine du portail PLANETE (CEM Nguinth, année scolaire 2023-2024) montre une présentation plus détaillée que le bulletin actuellement codé dans EduKongo :
- identité de l'établissement, année scolaire, niveau, série, effectif et moyenne de classe ;
- identifiant élève (IEN), identité, date et lieu de naissance, classe et historique de redoublement ;
- colonnes disciplines, devoirs, composition, moyenne, coefficient, moyenne pondérée, rang et appréciations ;
- totaux des coefficients et des moyennes pondérées, moyenne générale et rang ;
- retards, absences avec distinction des justifiées, observations du conseil des professeurs, décision/mentions, signature du chef d'établissement et date d'édition ;
- le spécimen comporte une note relative au duplicata : cette mention ne doit pas être copiée dans EduKongo sans vérifier la règle applicable à l'établissement et au pays.

Source : bulletin du second semestre publié sur le domaine PLANETE Éducation Sénégal : https://planete.education.sn/DATAS/BULLETINS/2023/3062996891/1/19729/2023_19729_1.pdf

Le guide PLANETE Élève 2026-2027 confirme le parcours numérique : consultation des moyennes par semestre, puis téléchargement du bulletin PDF une fois publié par l'établissement : https://senprof2.education.sn/Encadreurs/Guides/Guide_PLANETE_Eleve_Web_SIMEN_2026_2027_FINAL.pdf

### RDC : uniformisation nationale et certification ministérielle

Une publication du ministère indique que les bulletins définitifs sont produits/distribués par l'autorité nationale et que le ministère vise l'uniformisation du modèle entre provinces éducationnelles. Avec le communiqué du 10 juillet 2025, cela renforce la règle : EduKongo peut générer un relevé interne ou un bulletin d'établissement, mais ne doit pas se faire passer pour le bulletin définitif officiel du ministère.

Sources :
- MINEDU-NC, article sur l'uniformisation du modèle de bulletin, 6 juillet 2023 : https://www.edu-nc.gouv.cd/actualites/kasai-le-proved-du-kasai-2-eclaire-lopinion-sur-le-dossier-de-labsence-des-bulletins-scolaires-durant-trois-annees-scolaires
- MINEDU-NC, communiqué du 10 juillet 2025 : https://edu-nc.gouv.cd/communiques/clarifications-et-assurances-du-ministere-de-leducation-nationale-et-nouvelle-citoyennete-concernant-la-production-des-bulletins-scolaires

### Congo-Brazzaville : reçu d'inscription et paiement périodique

Le guide CongoEdu présente un reçu imprimable d'inscription avec année scolaire, intitulé du frais, nom du payeur, identité de l'élève, niveau, montant en chiffres, date et gestionnaire. Il décrit aussi un écran séparé pour les paiements mensuels. Cela confirme qu'EduKongo doit permettre plusieurs types de frais et échéances, plutôt que de déduire les frais uniquement du texte libre « motif ».

Source : Guide utilisateur CongoEdu, pages du module inscriptions/paiements : https://www.congoedusoft.cg/congoedu/inscriptions/User_guide.pdf

### Côte d'Ivoire : reçu de recette publique — comparaison, pas modèle de caisse scolaire

Un spécimen de reçu de paiement du Trésor public associé à des frais d'inscription dans l'enseignement supérieur fait apparaître une référence de paiement, la date/heure, l'identité du redevable, le téléphone, le montant de l'avis, le reste à payer, le lieu de paiement, le détail de la nature de recette et le total. C'est une source utile pour l'expérience de paiement numérique et le rapprochement, mais ce n'est pas un reçu de caisse d'école primaire ou secondaire et ne doit pas être copié comme modèle réglementaire scolaire.

Source : exemple de reçu de paiement des avis de recettes du Trésor public, publié sur Scribd : https://fr.scribd.com/document/824330710/recu-paiement-17345267492644989

### Cameroun et Gabon : limites de validation

- Le document MINESEC consulté confirme une structure administrative bilingue pour les demandes d'attestation de réussite et de relevé de notes, mais ne fournit pas à lui seul un modèle de bulletin scolaire périodique. Les sous-systèmes francophone et anglophone doivent être étudiés séparément.
- La recherche effectuée dans cette passe n'a pas identifié de modèle de bulletin officiel gabonais récent directement publiable par une source ministérielle. Aucun gabarit gabonais ne sera donc préchargé comme « officiel » à ce stade.

Source camerounaise : MINESEC, formulaire de demande d'attestation de réussite/relevé de notes : https://www.minesec.gov.cm/web/attachments/article/145/Demande%20attestation%20de%20reussite.pdf


## 11. Premier socle logiciel isolé

Deux modules métier indépendants de l'interface ont été ajoutés dans la branche de travail :

- `src/school-documents.mjs` : moyenne pondérée configurable, synthèse de bulletin sans décision automatique, préparation de reçu avec état de confirmation, cumul, solde et trop-perçu.
- `src/bulletin-templates.mjs` : validation d'un gabarit, statut documentaire explicite et résolution stricte par pays/secteur/cycle/période. Aucun modèle d'un autre pays n'est emprunté automatiquement. Un modèle n'est qualifié de vérifié officiel que si une validation nominative et datée est renseignée.

Les profils pays ne sont pas encore préchargés dans l'application : les exemples disponibles sont de niveaux d'autorité différents et certains pays n'ont pas encore de gabarit officiel récent vérifié. Le socle est volontairement neutre jusqu'à validation documentaire.

Couverture locale isolée au 29 décembre 2026 : 20 tests ciblés réussis avec Node 22 (14 calculs/reçus + 6 règles de gabarits). Cette vérification ciblée ne remplace pas la suite complète, le build Vite/Wrangler, les tests PostgreSQL isolés ni la recette visuelle mobile.


### Coordination avec les travaux scolaires déjà ouverts

- La PR #13 porte déjà le correctif d'interface du bulletin qui remplace la décision automatique fondée sur la moyenne par « À statuer par le conseil ». La présente PR n'édite pas `index.html` et ne duplique pas ce correctif.
- Les PR #15 et #16 documentent séparément les années scolaires, les parcours historiques et la table de snapshots `edukongo_history`. Le futur registre des reçus devra rester distinct de ces snapshots techniques.
- La PR #21 documente des limites d'autorisation serveur pour le personnel. Les futures écritures de caisse doivent donc vérifier le rôle et l'établissement côté serveur, sans considérer les contrôles d'interface comme suffisants.
- La présente branche est basée sur `main`, reste autonome et n'intègre pas automatiquement les PR ouvertes ci-dessus. La réintégration devra être faite après vérification de l'ordre des branches et des changements déjà validés.
