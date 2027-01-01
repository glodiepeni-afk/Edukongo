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
Le parcours Caissier attribue désormais les numéros lors de l’écriture validée par le serveur, sous contrôle de version de l’établissement. Le serveur renvoie également un état de confirmation et une date de validation ; l’interface ne présente la quittance comme officielle et ne permet son impression qu’après réception de ces informations. Les paiements hors ligne restent des enregistrements internes non officiels jusqu’à leur synchronisation réussie. Les reçus historiques restent conservés et ne sont jamais renumérotés. Une collision historique de numéros bloque toute nouvelle émission jusqu’à vérification, sans correction automatique de l’historique.

Cette garantie couvre le parcours de synchronisation du rôle Caissier. Elle ne doit pas être extrapolée aux autres parcours d’encaissement, qui doivent encore être alignés avant de parler d’une numérotation globale à toute l’application.

Le calcul du solde ne comptabilise le paiement courant que lorsque son statut est explicitement confirmé ; un paiement en attente ou annulé ne réduit donc pas le reste à payer. Un trop-perçu reste affiché séparément et ne transforme pas automatiquement le document en quittance de solde exacte. La confirmation du paiement et l'attribution du numéro officiel doivent provenir d'un mécanisme vérifiable, et non d'une simple configuration du document.
