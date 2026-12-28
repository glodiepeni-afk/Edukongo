# Catalogue national des matières — EduKongo

## Objet et règle de fiabilité

Le catalogue propose des matières de référence lors de la configuration d'un établissement. Il ne remplace pas les arrêtés, programmes détaillés, horaires, coefficients, options ou instructions des inspections nationales. Les données sont versionnées et chaque pays/voie/cycle porte une source et un périmètre de validité.

**Règle de sécurité pédagogique :** une matière ne doit jamais être affichée comme officiellement obligatoire pour une classe si la source consultée ne couvre pas cette classe. Les matières historiques déjà enregistrées dans une école restent prioritaires et ne sont pas remplacées par ce catalogue.

## Pays intégrés dans cette première version

### République du Congo (CG — Congo-Brazzaville)

Source juridique consultée : arrêté n°10161 MEPPSA-CAB du 22 août 2022, publié dans *Les Dépêches de Brazzaville* du 15 septembre 2022. Il approuve les programmes éducatifs révisés des domaines d'apprentissage du français, des mathématiques et des sciences (SVT) pour CP1-CP2 et 6e-5e ; l'article 3 prévoit leur généralisation aux classes restantes du primaire et du premier cycle secondaire à partir de 2023-2024.

Matières dont l'approbation est explicitement vérifiée dans cette source :
- Français
- Mathématiques
- Sciences de la vie et de la Terre (SVT)

Périmètre vérifié : CP1, CP2, 6e, 5e, 4e et 3e (l'arrêté précise le calendrier d'extension). La source consultée ne donne pas la liste exhaustive de toutes les disciplines de ces classes. EduKongo n'invente donc pas les autres matières et demande à l'établissement de les compléter selon les textes et documents de l'INRAP/inspection applicables.

Le portail officiel MEPPSA consulté présente une page Ressources mais indique actuellement qu'aucun programme n'est disponible au téléchargement. Les documents PDF complets annoncés précédemment n'ont donc pas été traités comme acquis.

#### Référentiels INRAP archivés utiles pour compléter le primaire et le collège
Une copie consultable d'un ouvrage de programmes de l'INRAP, édition 2018, identifie explicitement les disciplines du cycle d'éveil (CP1-CE1) : activités d'observation et d'éveil, français, mathématiques, éducation pour la santé, EPS, arts plastiques, éducation musicale, éducation civique/morale et éducation pour la paix. Pour le cycle de fixation (CE2-CM2), l'ouvrage détaille aussi histoire, géographie, SVT, sciences physiques, technologie, initiation à la production et éducation à la vie familiale, en plus des disciplines communes.

Une copie d'un guide pédagogique INRAP du collège (programmes 2002, édition 2009) présente une grille horaire comportant français, histoire, géographie, anglais, mathématiques, sciences physiques, SVT, dessin, musique et EPS ; l'EVF/EMP est également référencée par un arrêté de 1996. Ces listes sont des références historiques officielles reproduites dans des copies hébergées par un tiers. Elles ne sont pas injectées comme matières obligatoires actuelles par défaut : l'arrêté de 2022 a révisé les domaines français, mathématiques et sciences et la disponibilité du programme complet actualisé par classe n'a pas pu être confirmée dans le portail ministériel consulté.

Sources archivées (copies consultables, hébergement tiers) :
- Programme de l'enseignement primaire, INRAP, édition 2018 : https://fr.scribd.com/document/1098647279/Programme-et-guide-du-primaire-2018-1-1
- Guide pédagogique collège, INRAP, programmes 2002, édition 2009 : https://fr.scribd.com/document/894068219/231970fre-1

Sources :
- Arrêté n°10161, 22 août 2022 : https://www.lesdepechesdebrazzaville.fr/_zbhfiles/download.php?doc=20220915_DBZ_DBZ_ALL.pdf#page=6
- Portail ressources MEPPSA : https://www.meppsa.cg/ressources
- ACI, relecture des programmes restants (janvier 2023) : https://www.aci.cg/congo-education-relecture-des-manuels-du-nouveau-programme-scolaire/

### République démocratique du Congo (CD / RDC)

Source : portail officiel du Ministère de l'Éducation nationale et Nouvelle Citoyenneté, page Programmes nationaux. Le catalogue distingue les enseignements primaire, secondaire général et technique. La page ministérielle présente notamment :
- Primaire : français, mathématiques, éveil (sciences, histoire, géographie), langues nationales, éducation civique et morale, EPS, arts plastiques et musique.
- Secondaire général : français, mathématiques, physique, chimie, biologie/SVT, histoire, géographie, éducation civique, anglais et langues nationales ; philosophie et économie sont citées pour le secondaire supérieur.
- Technique : enseignements généraux et spécialités par option ; ne pas importer la liste générale comme liste exhaustive d'une filière technique.

Le catalogue secondaire est une liste de domaines/matières de cadrage, pas une grille complète par option, année ou coefficient. Les programmes détaillés doivent être sélectionnés selon la section/option et l'année d'études.

Sources :
- Programmes nationaux : https://edu-nc.gouv.cd/programmes-nationaux
- Documentation et programmes : https://edu-nc.gouv.cd/documentation?category=programmes

### République du Cameroun (CM)

Source : document de programmes du MINESEC pour le premier cycle de l'enseignement secondaire général (6e-5e), publié sur le domaine officiel files.minesec.gov.cm. Le document répartit les disciplines en cinq domaines :
- Langues et littératures : français, anglais, langues vivantes II, langues anciennes, littérature.
- Sciences et technologies : mathématiques, sciences (physique, chimie, technologie, SVT), informatique.
- Sciences humaines : histoire, géographie, éducation à la citoyenneté.
- Développement personnel : EPS, travail manuel.
- Arts et cultures nationales : langues nationales, cultures nationales, arts.

Ce référentiel n'est préchargé que pour le collège 6e-5e. Le Cameroun possède des sous-systèmes francophone et anglophone : EduKongo ne doit pas fusionner leurs classes, matières, appellations ou calendriers. Le primaire et le lycée ne sont pas préremplis dans cette première version faute d'un référentiel de programme complet vérifié pour ces cycles dans le périmètre de cette collecte.

Sources :
- Programmes MINESEC 6e-5e : https://files.minesec.gov.cm/2g/HISTOIRE_6e_5e_ESG.pdf
- Liste officielle des manuels MINEDUB 2025-2026 (primaire et maternelle, document de manuels et non programme complet) : https://www.minedub.cm/wp-content/uploads/2025/04/MANUELS-SCOLAIRE-2025-2026.pdf

## Fonctionnement dans EduKongo

- Le pays est sélectionné lors de la création de l'établissement.
- Les matières référencées sont préremplies dans le champ modifiable du parcours général.
- Le pays, la version du catalogue et les valeurs de préremplissage sont conservés dans `academic_setup`.
- Les matières personnalisées déjà saisies ne sont pas écrasées lors d'un changement de pays ; seules les valeurs encore égales au préremplissage précédent peuvent être remplacées.
- Dans l'espace de notes, les matières propres à l'établissement restent prioritaires. Les matières nationales enregistrées lors de l'approbation servent de repli uniquement lorsque l'établissement n'a pas encore une liste personnalisée pour la classe.
- Les établissements existants sans code pays ne sont pas reclassés et conservent leurs matières historiques/fallback actuelles.
- Les coefficients, volumes horaires, barèmes d'examens et séries techniques ne sont pas déduits de la simple liste des matières.

## Extensions à poursuivre

Ajouter pays par pays uniquement après collecte des textes officiels : Gabon, Tchad, République centrafricaine, Sénégal, Côte d'Ivoire, Bénin, Togo, Burkina Faso, Mali, Niger, Rwanda et autres systèmes demandés. Pour chaque ajout : ministère source, date/version, cycle, classe, sous-système, secteur général/technique, filière/option, disciplines, éventuels coefficients et limites documentaires. Les contenus techniques doivent rester séparés par spécialité.
