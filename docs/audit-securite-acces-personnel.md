# Audit et correction — accès du personnel

Date : 1er janvier 2027  
Périmètre : accès du personnel, lecture/écriture des données scolaires, synchronisation et copies locales.  
État : correction implémentée sur la branche de travail et validée sur une base PostgreSQL temporaire. Aucune migration n'a été appliquée en production.

## Constat initial

L'ancien contrôle permettait aux comptes enseignants de recevoir les notes et matières de l'établissement et d'envoyer des collections sans vérifier leur classe ni leur matière. Le nom de professeur affiché dans les bulletins était un texte libre, pas une identité de compte authentifié.

## Correction réalisée sur la branche

- La direction peut approuver et révoquer chaque couple enseignant / classe / matière dans « Personnel en ligne ».
- Chaque affectation est liée à l'identifiant du compte authentifié et à l'établissement. Les noms affichés dans les bulletins ne servent jamais de preuve d'autorisation.
- Un enseignant ne reçoit que les élèves des classes affectées, les notes des matières attribuées et les présences correspondantes.
- Les enseignants, surveillants et caissiers ne reçoivent que l'identifiant, le nom et la classe des élèves ; les coordonnées des responsables légaux ne leur sont pas transmises. Le secrétariat conserve les informations nécessaires aux inscriptions.
- Les modifications de notes et de présences sont contrôlées côté serveur. Les tentatives hors classe ou hors matière sont refusées, même si elles contournent l'interface.
- Un enseignant ne peut plus modifier le catalogue des matières ni les affectations.
- Un compte sans affectation active ne reçoit aucune donnée scolaire. La connexion enseignant est bloquée si les nouvelles règles serveur ne sont pas installées.
- Le retrait du rôle enseignant ou du compte révoque automatiquement ses affectations actives.
- Les périodes clôturées conservent leur protection existante.

## Copies locales et fonctionnement hors ligne

Les copies locales des enseignants sont filtrées à chaque synchronisation en ligne selon les affectations actives. Les sauvegardes importées, les copies de récupération avant conflit et les saisies de notes refusées sont également filtrées avant affichage ou export. Les modifications hors ligne encore dans le périmètre autorisé sont fusionnées avec la dernière version du serveur lorsque la base de synchronisation locale existe ; en cas de conflit, la version serveur est prioritaire et une copie chiffrée limitée au périmètre autorisé est conservée localement. L'interface de restauration manuelle de cette copie n'est pas encore exposée.

L'accès hors ligne d'un enseignant exige une validation en ligne datant de moins de 24 heures. Cela réduit la durée pendant laquelle un appareil déconnecté peut conserver une ancienne autorisation. Un appareil déjà ouvert et déconnecté ne peut toutefois pas recevoir une révocation instantanée : la protection est réévaluée à la prochaine reconnexion ou à la prochaine ouverture de session.

## Tests réalisés

Les tests SQL s'exécutent dans une base PostgreSQL temporaire, jamais sur le projet de production. Ils couvrent notamment :

- accès autorisé à la classe et à la matière attribuées ;
- refus d'une autre classe et d'une autre matière ;
- filtrage des présences générales et par matière ;
- refus de modification du catalogue des matières ;
- conservation des notes hors périmètre ;
- absence de données pour un enseignant sans affectation ;
- révocation immédiate côté serveur ;
- révocation automatique lors d'un changement de rôle ;
- conservation des protections des périodes clôturées.
- refus des écritures croisées : le surveillant ne peut pas modifier la caisse, le caissier ne peut pas modifier les inscriptions et le secrétariat ne peut pas modifier les notes.

Le scénario SQL des périodes clôturées conserve ses 18 vérifications existantes. Un scénario complémentaire valide le cloisonnement des affectations, la révocation et la conservation des données.

## Mise en service — étape manuelle obligatoire

Le nouveau fichier `EduKongo-Affectations-Enseignants.sql` doit être exécuté séparément dans chaque projet scolaire, après `EduKongo-Equipe.sql`. Il ne migre ni ne reclasse les données historiques et n'accorde aucune affectation automatiquement.

Après installation, la direction devra attribuer explicitement les classes et matières à chaque enseignant dans « Personnel en ligne ». Les enseignants existants sans affectation resteront sans accès aux données scolaires jusqu'à cette validation.

**Aucune base de production n'a été modifiée, aucun déploiement n'a été effectué et la PR n'a pas été fusionnée.**

## Limites de l'audit

Cette correction traite le périmètre enseignant décrit ci-dessus. Elle ne constitue pas une certification de tous les rôles ni de tous les flux de la plateforme. Les autres autorisations devront être examinées séparément avant une mise en service générale.


## Rôle distinct — Directeur des études

Le rôle « Directeur des études » est séparé du rôle « Directeur d’établissement ». Il peut consulter les informations pédagogiques nécessaires (élèves avec données scolaires limitées, notes, matières, calendrier et organisation des cours) et gérer les affectations enseignant / classe / matière. Il ne reçoit pas les paiements et ne peut pas administrer les comptes du personnel, les abonnements, les paramètres généraux ou les fonctions de propriétaire.

Les affectations sont contrôlées côté serveur. Le rôle ne peut pas s'accorder lui-même des droits : il doit être attribué par le directeur de l'établissement. La vue pédagogique est en lecture seule pour les autres données ; les actions d'approbation et de révocation passent par les fonctions dédiées. La migration complémentaire `EduKongo-Directeur-Etudes.sql` doit être exécutée après les scripts de gestion du personnel et d'affectations enseignants.

Le rôle dispose désormais d'un tableau « Suivi pédagogique » en lecture seule : effectifs, moyennes par classe, résultats par matière et suivi individuel par trimestre. Les notes et données d'évaluation ne peuvent pas être modifiées depuis cet espace. Les affectations des enseignants restent la seule opération de gestion pédagogique disponible dans « Personnel en ligne ».

Le test PostgreSQL temporaire applique aussi la migration du rôle et vérifie que le directeur des études peut consulter les données pédagogiques et gérer les affectations, mais ne peut ni modifier les notes ni administrer les comptes du personnel. Il vérifie également que les coordonnées des responsables légaux et les dates de naissance, non nécessaires au suivi pédagogique, ne sont pas renvoyées.

Cette séparation est implémentée sur la branche de travail ; elle n'est pas encore activée sur les établissements tant que la migration n'a pas été appliquée.


## Protection des comptes lors des invitations

Si l'enregistrement du rôle scolaire échoue après l'envoi d'une invitation, le traitement ne supprime jamais le compte global concerné. Un même compte peut être utilisé dans plusieurs établissements ; sa suppression pourrait donc couper des accès légitimes ailleurs. L'échec est signalé sans accorder d'accès à l'établissement ciblé. Un contrôle automatique vérifie que cette suppression globale ne peut pas être réintroduite dans ce parcours.


## Préservation des données lors des synchronisations du personnel

Les écritures du secrétariat, de la caisse et de la surveillance ne remplacent plus
aveuglément les tableaux complets envoyés par un appareil. Les dossiers, paiements
et incidents sont fusionnés par identifiant, en conservant les enregistrements absents
d'une copie partielle ainsi que les champs non modifiés d'un dossier existant.
Les présences sont fusionnées par date et par élève afin qu'une mise à jour d'un élève
ne remplace pas les valeurs des autres élèves de la même journée.

Des tests SQL couvrent désormais la conservation des champs personnels non modifiés,
des autres élèves, des paiements et des présences pendant ces synchronisations.
Cette protection n'autorise pas la suppression d'un dossier par omission dans une
synchronisation partielle : les suppressions doivent rester une opération explicite
et contrôlée, et non être déduites d'une copie locale incomplète.

## Révocation lors du retrait du personnel

Le déclencheur distingue explicitement la suppression d'un membre du personnel du changement de rôle. Dans les deux cas, les affectations actives correspondantes sont révoquées sans supprimer leur historique. Un scénario PostgreSQL temporaire vérifie désormais qu'aucune affectation ne reste active après la suppression du membre.


## Protection des reçus et numérotation

Pour les paiements enregistrés par le rôle Caissier, le numéro de reçu est attribué côté serveur au moment de l'écriture, en s'appuyant sur la version courante de l'établissement. Deux appareils qui créent un paiement simultanément ne peuvent donc pas faire confirmer chacun un même prochain numéro : l'un des envois doit d'abord résoudre le conflit de version puis être réessayé.

Un reçu déjà enregistré est traité comme immuable par ce parcours : une synchronisation ultérieure ne peut pas modifier son montant, son élève, sa date ou ses autres informations. Les nouveaux paiements exigent un identifiant stable, un élève existant et un montant strictement positif. Le numéro déjà confirmé par le serveur est conservé lors d'une nouvelle tentative provenant d'un appareil qui aurait encore une copie locale plus ancienne.

Cette règle concerne le parcours de synchronisation du personnel de caisse. Elle ne doit pas être présentée comme une numérotation universelle pour tous les parcours de paiement tant que les autres parcours d'encaissement n'ont pas été alignés et testés.

Lors de l'import avec fusion d'une sauvegarde, les numéros de reçus existants sont désormais conservés tels quels. Si la fusion détecte deux paiements distincts portant le même numéro, elle est interrompue avec un avertissement au lieu de renuméroter silencieusement les reçus. Cela évite qu'une opération de restauration change les références déjà remises aux familles.

## Validation des présences de surveillance

Les présences envoyées par le rôle Surveillant sont contrôlées avant toute fusion : date au format attendu, identifiant d'élève existant, statut booléen et, pour les présences par matière, classe et matière connues ainsi qu'appartenance de l'élève à cette classe. Un catalogue de matières mal formé est traité comme invalide plutôt que de provoquer une lecture non contrôlée.

Quatre scénarios SQL négatifs vérifient le refus d'un élève inconnu, d'un élève rattaché à une autre classe, d'une matière inconnue et d'un statut de présence non booléen. Les autres présences déjà enregistrées restent préservées lors d'une mise à jour partielle.
