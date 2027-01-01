## Configuration et choix des modèles (socle ajouté)

EduKongo doit proposer un catalogue de formats, puis laisser l'établissement créer sa propre variante. Les propositions ne sont pas présentées comme des modèles ministériels homologués.

### Bulletins proposés
- Bulletin trimestriel, semestriel ou annuel.
- Relevé de contrôle continu.
- Relevé d'examen.
- Bulletin technique/professionnel, avec rubriques distinctes pour matières générales, professionnelles, travaux pratiques et stage.

### Reçus et documents de caisse proposés
- Reçu simple de paiement.
- Reçu de paiement partiel avec cumul et solde.
- Quittance de solde, réservée à une obligation effectivement soldée.
- Reçu d'inscription.
- Reçu d'échéance.
- État récapitulatif des paiements.

### Personnalisation prévue
L'établissement peut renommer le modèle, activer/désactiver les champs autorisés, personnaliser les libellés, choisir les rubriques et régler des options visuelles (orientation, logo, bordure). La configuration doit être propre à l'établissement et versionnée. La sélection d'un gabarit ne change jamais les notes, coefficients, paiements ou règles de calcul. Les données calculées, les décisions du conseil, les numéros de reçu et les statuts de paiement restent soumis à leurs règles métier et de sécurité ; une configuration visuelle ne peut ni fabriquer une confirmation de paiement, ni modifier une décision validée.

Le socle logiciel de cette possibilité est dans `src/document-configuration.mjs`. Il fournit le catalogue, la création d'une configuration à partir d'un modèle proposé, la validation et la mise à jour immuable. Cette étape expose l'API métier et ses tests ; l'écran de paramétrage et la persistance multi-appareils dans l'application restent à intégrer et à vérifier avant activation en production.

### État de l’intégration des reçus
Le module métier de préparation des reçus est distinct de l’écran de caisse existant. Celui-ci conserve encore un parcours local historique avec une numérotation calculée sur l’appareil ; cette numérotation ne constitue pas une référence officielle garantie entre plusieurs appareils. Depuis la correction de sécurité, l’écran conserve l’historique mais présente ces paiements comme des enregistrements internes non validés : il ne les affiche plus comme des reçus officiels et ne propose plus leur impression comme quittance. La validation serveur et la numérotation atomique restent à intégrer. Tant qu’une attribution serveur atomique, une confirmation vérifiable et la conservation de l’historique ne sont pas raccordées à l’interface, les documents issus de ce parcours ne doivent pas être présentés comme des quittances officielles. La présente étape renforce les règles du module métier, mais ne prétend pas avoir terminé ce raccordement.

Le calcul du solde ne comptabilise le paiement courant que lorsque son statut est explicitement confirmé ; un paiement en attente ou annulé ne réduit donc pas le reste à payer. Un trop-perçu reste affiché séparément et ne transforme pas automatiquement le document en quittance de solde exacte. La confirmation du paiement et l'attribution du numéro officiel doivent provenir d'un mécanisme vérifiable, et non d'une simple configuration du document.
