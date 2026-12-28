# Secteur d’enseignement et cycles au moment de l’inscription

## Décision fonctionnelle

À la création d’une demande d’établissement, le responsable doit choisir deux dimensions indépendantes :

1. **Secteur d’enseignement**
   - général ;
   - technique et professionnel ;
   - mixte (général + technique et professionnel).

2. **Cycles effectivement proposés**
   - collège uniquement ;
   - lycée uniquement ;
   - collège et lycée.

Les choix ne doivent pas être déduits l’un de l’autre. En particulier, un établissement technique peut proposer le collège, le lycée ou les deux. « Technique — collège et lycée » est une combinaison valide et courante.

## Règles de création

- Ces deux choix sont obligatoires avant l’envoi de la demande.
- Les choix sont visibles dans le récapitulatif de demande et dans l’espace propriétaire de validation.
- La validation de la demande conserve exactement les choix soumis.
- Le secteur et les cycles deviennent la configuration pédagogique initiale de l’établissement.
- Le secteur mixte autorise les parcours généraux et techniques sans fusionner leurs référentiels.
- Les structures, séries, matières, ateliers, stages, emplois du temps, conseils et bulletins proposés ensuite doivent dépendre du secteur et des cycles déclarés.
- Ne pas proposer automatiquement des classes ou matières non pertinentes pour le secteur/cycle.

## Compatibilité et préservation

L’inventaire du code montre deux parcours distincts :
- inscription cloud par `edukongo_request_school`, actuellement appelée avec `p_name`, `p_school_type` et `p_manager_title` ;
- création locale/hors ligne, qui enregistre actuellement `schoolType` dans le dossier local.

L’inventaire SQL de production confirme l’existence de `edukongo_school_requests`, mais la requête de définition n’a pas fourni de définition exploitable de `edukongo_request_school`. Il serait dangereux de supposer que le RPC accepte déjà de nouveaux paramètres ou de changer sa signature à l’aveugle.

En conséquence :
- aucune migration ni modification de production n’est autorisée par ce document ;
- ne pas remplacer les valeurs historiques de `school_type` ;
- ajouter les nouveaux champs de manière additive, après inspection du RPC réel, de la table de demandes, du RPC d’approbation et du modèle de données de l’établissement ;
- conserver les anciennes demandes et les établissements existants sans reclassement automatique ;
- les valeurs historiques inconnues doivent rester inchangées et être présentées comme « à confirmer », jamais interprétées automatiquement comme général ou technique.

## Contrat de données cible

Les données nouvelles doivent séparer clairement :
- `education_sector` : `general`, `technical`, `mixed` ;
- `school_cycles` : ensemble non vide parmi `college`, `lycee`.

Le type d’établissement historique peut rester présent pour compatibilité, mais ne doit plus servir à déduire le secteur ou les cycles. La validation serveur doit refuser les valeurs inconnues, les tableaux vides et les doublons.

## Contrôles et tests requis avant activation

1. Les six combinaisons secteur/cycle autorisées sont enregistrées sans perte.
2. Un établissement technique « collège et lycée » reste technique dans le dossier, les listes et les écrans de validation.
3. Le secteur mixte n’efface ni ne confond les parcours général et technique.
4. Une demande incomplète ou contenant un secteur/cycle invalide est refusée côté serveur.
5. L’approbation copie les choix de la demande vers la configuration de l’établissement.
6. Les demandes et écoles historiques restent inchangées.
7. Les administrateurs d’école ne peuvent pas modifier rétroactivement ces attributs sensibles sans permission explicite et journalisation.
8. Les écrans et documents imprimés affichent le secteur et les cycles de façon cohérente.

## Déploiement prudent

Étapes obligatoires : audit complet des RPC et schémas réels, migration additive testée sur PostgreSQL isolé, tests des demandes et approbations, vérification RLS/grants, test de compatibilité des anciens clients, puis recette navigateur et mobile. Pas de déploiement production avant réussite de ces étapes.
