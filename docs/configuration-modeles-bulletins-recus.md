## Configuration et choix des modèles (socle ajouté)

EduKongo doit proposer un catalogue de formats, puis laisser l'établissement créer sa propre variante. Les propositions ne sont pas présentées comme des modèles ministériels homologués.

### Bulletins proposés
- Bulletin trimestriel, semestriel ou annuel.
- Relevé de contrôle continu.
- Relevé d'examen.
- Bulletin technique/professionnel, avec rubriques distinctes pour matières générales, professionnelles, travaux pratiques et stage.

### Reçus et documents de caisse proposés
- Reçu simple de paiement.
- Reçu de paiement partiel avec cumul des versements enregistrés ; le solde restant n’est pas calculé par ce modèle.
- Quittance de solde, réservée à une obligation effectivement soldée.
- Reçu d'inscription.
- Reçu d'échéance.
- Reçu avec cumul des paiements enregistrés pour l’élève (ce modèle n’est pas encore un état comptable détaillé).

### Personnalisation prévue
L'établissement peut renommer le modèle, activer/désactiver les champs autorisés, personnaliser les libellés, choisir les rubriques et régler des options visuelles (orientation, logo, bordure). La configuration doit être propre à l'établissement et versionnée. La sélection d'un gabarit ne change jamais les notes, coefficients, paiements ou règles de calcul. Les données calculées, les décisions du conseil, les numéros de reçu et les statuts de paiement restent soumis à leurs règles métier et de sécurité ; une configuration visuelle ne peut ni fabriquer une confirmation de paiement, ni modifier une décision validée.

Le socle logiciel de cette possibilité est dans `src/document-configuration.mjs`. Il fournit le catalogue, la création d'une configuration à partir d'un modèle proposé, la validation et la mise à jour immuable. Cette étape expose l'API métier et ses tests ; l'écran de paramétrage et la persistance multi-appareils dans l'application restent à intégrer et à vérifier avant activation en production.


## Intégration dans l'interface EduKongo

Une première interface est ajoutée dans les rubriques **Bulletins** et **Frais**, accessible au rôle Directeur :

- sélection du format proposé et personnalisation de son intitulé ;
- réinitialisation des options spécifiques lors du changement de modèle, afin de ne pas conserver involontairement les cases d’un modèle précédent ;
- activation/désactivation des colonnes de notes, du rang, des appréciations et des signatures ;
- personnalisation des informations affichées sur les reçus ;
- enregistrement des préférences dans `db.schoolProfile.documentTemplates`, donc dans les données de l'établissement synchronisées par le mécanisme existant ;
- édition et sauvegarde de l'appréciation générale d'un élève depuis son espace Bulletin ;
- saisie facultative du payeur, du mode de paiement et de la référence de transaction sur les nouveaux paiements.

Les anciens paiements restent lisibles : les nouveaux champs sont facultatifs et les reçus historiques affichent « Non renseigné » lorsque l'information n'existait pas.

**Limites maintenues volontairement :** les formats semestriel et annuel changent le modèle et son intitulé, mais les notes disponibles dans le module restent celles du trimestre sélectionné. Le cumul affiché sur un reçu correspond aux paiements enregistrés pour l'élève, sans calculer le solde restant dû ni produire un état comptable détaillé. Le modèle de reçu partiel le signale explicitement. Il ne s'agit pas d'une quittance certifiant un solde soldé. Le format « Quittance de solde » affiche explicitement un avertissement et ne prétend pas certifier le solde intégral. La numérotation actuelle des reçus demeure locale ; la séquence serveur et le registre transactionnel nécessitent un chantier backend séparé avant toute utilisation comptable multi-appareils.


### Statut des justificatifs de caisse locaux

Les reçus produits par l'écran actuel sont des justificatifs de saisie locale : leur référence est locale à l'appareil/aux données synchronisées et ne constitue pas un numéro serveur transactionnel. Ils ne certifient pas un encaissement bancaire ou Mobile Money. Avant l'activation d'une quittance officielle, il faut un statut de paiement confirmé et une référence unique attribuée côté serveur, avec contrôle des droits et du périmètre de l'établissement. Le document d'interface porte donc explicitement la mention « Saisie locale · non certifiée ».


### Calcul des résultats incomplets

La moyenne générale ne doit pas être calculée à partir d'un sous-ensemble de matières : chaque matière attendue dans la classe doit disposer d'une évaluation complète pour la période. Une matière absente ou une évaluation partielle entraîne un résultat « incomplet », et non une note zéro ni une moyenne artificiellement élevée. Les anciennes notes simples restent lues lorsqu'aucune donnée issue du format à trois devoirs et une composition n'est présente. Les coefficients manquants conservent la valeur historique 1 ; les coefficients explicitement invalides ne sont pas utilisés pour produire une moyenne.


### Périmètre des matières et secteurs d’enseignement

Le calcul de la moyenne générale utilise d’abord la liste de matières explicitement configurée pour la classe dans `db.subjects[classe]`. Si aucune liste explicite non vide n’est configurée, il se limite aux matières effectivement enregistrées pour l’élève et la période : les listes génériques de présentation ne sont pas considérées comme un programme officiel ou obligatoire. Cela évite d’imposer automatiquement des matières du secondaire général aux établissements techniques, mixtes ou aux établissements ayant un programme propre. Dans ce dernier cas, la direction doit configurer la liste complète des matières pour que l’application puisse signaler aussi les matières attendues mais sans note. Les matières effectivement enregistrées restent toutes prises en compte et une évaluation partielle bloque toujours la moyenne.


### Import et fusion des programmes scolaires

Lors de la fusion d’une sauvegarde, les matières importées sont réunies avec les matières déjà explicitement configurées pour la classe. La fusion ne doit pas injecter automatiquement la liste générique de présentation dans un programme technique, mixte ou personnalisé. La liste générique reste une aide d’affichage lorsqu’aucun programme explicite n’est configuré; elle ne doit pas être ajoutée silencieusement aux données importées.
