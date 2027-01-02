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
La protection visuelle est en place : un enregistrement local est présenté comme document interne non officiel et l’impression d’une quittance officielle est conditionnée à un statut de confirmation serveur. Les données historiques restent conservées et les fusions de sauvegardes refusent une collision de numéros au lieu de renuméroter silencieusement les documents.

**Limite importante confirmée lors de l’audit du 1er janvier 2027 :** le parcours de synchronisation du rôle Caissier transmet encore le tableau des paiements par une mise à jour générale des données de l’établissement. Cette écriture ne fournit pas encore de mécanisme dédié qui attribue atomiquement un numéro officiel côté serveur, lie cette attribution à un identifiant de paiement idempotent et renvoie une confirmation autoritative à l’interface. Le statut local ne doit donc pas être interprété comme une confirmation serveur. La numérotation officielle multi-appareils n’est pas considérée comme opérationnelle et aucun reçu ne doit être présenté comme officiellement confirmé sur la seule base de la synchronisation générale.

Le parcours serveur dédié est maintenant préparé dans la branche de travail : contrôle du rôle, vérification de l’élève dans l’établissement, identifiant stable, attribution atomique sous verrou de ligne, reprise idempotente et protection contre les écritures directes. Les parcours Caissier et Direction utilisent la même confirmation. La migration reste à examiner sur une copie représentative et à appliquer dans un déploiement coordonné avant toute activation en production.

Les paiements locaux non confirmés sont désormais exclus des soldes, des totaux encaissés et des indicateurs financiers. Ils restent visibles dans l’historique avec la mention « Non validé ». Les anciens paiements sans statut sont conservés comme historiques afin de ne pas effacer arbitrairement les encaissements passés.

Le calcul du solde ne doit comptabiliser un paiement que lorsqu’un statut de confirmation autoritatif a été retourné par le serveur ; un paiement local, en attente ou annulé ne réduit pas le reste à payer. Un trop-perçu reste affiché séparément et ne transforme pas automatiquement le document en quittance de solde exacte.


### Contrôle final de la confirmation en caisse — 1er janvier 2027
- Correction d’un faux positif dans l’interface : la simple présence d’un paiement après synchronisation ne suffit plus à annoncer qu’il est confirmé.
- L’interface exige maintenant un statut `server_confirmed` et un numéro officiel positif avant d’ouvrir une quittance officielle.
- Les enregistrements locaux non validés sont explicitement étiquetés « Non validé » dans l’historique ; leur montant n’est pas présenté comme encaissé dans le total de la classe.
- Tests de régression Node et SQL ajoutés. Dans la branche, la confirmation serveur dédiée peut délivrer un numéro officiel ; sur le projet réel, le parcours ne sera actif qu’après application de la migration et déploiement coordonné de la version applicative.
- Aucune donnée historique n’est modifiée ; aucune migration réelle ni aucun déploiement n’est effectué.


### Confirmation centralisée de la caisse — 1er janvier 2027
- Le caissier n’utilise plus la synchronisation générale pour modifier la liste des paiements.
- Chaque paiement local est envoyé individuellement à une opération serveur dédiée, avec contrôle du rôle, de l’élève de l’établissement, du montant et de l’identifiant stable.
- Le serveur attribue le numéro officiel dans la même transaction que l’enregistrement, après verrouillage de la fiche de l’établissement. Les appels répétés avec le même identifiant retrouvent le reçu déjà attribué.
- Les paiements historiques restent conservés et leurs numéros sont pris en compte pour éviter toute collision. Les historiques présentant déjà des numéros dupliqués bloquent les nouvelles émissions jusqu’à vérification.
- Le chemin général d’écriture du personnel refuse désormais toute modification des paiements par un caissier.
- Cette évolution est préparée dans la branche de travail uniquement. Elle n’est pas active sur le projet réel tant que la migration n’a pas été examinée, approuvée et appliquée.

- Une protection de la fiche de l’établissement bloque aussi les modifications directes de l’historique des paiements, y compris par une synchronisation générale de direction. Seule l’opération de confirmation dédiée peut modifier cet historique.
- Les reçus locaux confirmés sur un ancien appareil mais absents du serveur sont rétrogradés en « Non validé » et conservés localement ; ils ne sont pas réémis automatiquement.
- La direction et le caissier passent par la même opération serveur. Les anciennes écritures locales sans statut restent conservées sur l’appareil sans être transformées automatiquement en reçus officiels.


### Migration serveur à appliquer ultérieurement
La protection de la caisse est isolée dans le fichier `EduKongo-Caisse-Securisee.sql`, à appliquer après les scripts de gestion du personnel. Elle remplace le chemin générique d’écriture des paiements, installe le verrou contre les modifications directes et ajoute l’opération de confirmation atomique. La migration n’a pas été appliquée au projet réel.


### Validation automatisée de la caisse — 1er janvier 2027
- CI réussie sur le commit `9c2e066bba79e3b45070d56f88bc024ec4a07b96` (exécution GitHub Actions `53219147463`).
- 116 tests Node réussis, compilation de production réussie et scénarios SQL PostgreSQL jetables réussis.
- Les tests SQL couvrent les autorisations, le refus des écritures directes, la conservation de l’historique, les numéros dupliqués, l’idempotence et la concurrence entre deux caissiers.
- Un test simultané vérifie que deux paiements différents obtiennent des numéros distincts et que deux appels concurrents avec le même identifiant ne créent qu’un seul reçu.
- Aucun déploiement, aucune fusion et aucune migration sur le projet réel. La PR reste en brouillon.
