# Secteur d’enseignement et cycles au moment de l’inscription

## Décision fonctionnelle

À la création d’une demande d’établissement, le responsable doit choisir deux dimensions indépendantes :

1. **Secteur d’enseignement**
   - général ;
   - technique et professionnel ;
   - mixte (général + technique et professionnel).

2. **Cycles effectivement proposés**
   - primaire uniquement (enseignement général) ;
   - collège uniquement ;
   - lycée uniquement ;
   - primaire + collège ;
   - collège + lycée ;
   - primaire + collège + lycée.

Le primaire appartient bien à l’enseignement général. Il doit être proposé explicitement lors de l’inscription d’une école générale. Pour un établissement technique et professionnel, les cycles techniques proposés sont le collège, le lycée ou les deux ; le primaire ne doit pas lui être attribué par défaut. Un établissement mixte peut déclarer le primaire général en plus de ses cycles secondaires généraux et/ou techniques.

Les choix ne doivent pas être déduits l’un de l’autre. En particulier, un établissement technique peut proposer le collège, le lycée ou les deux. « Technique — collège et lycée » est une combinaison valide et courante.

## Règles de création

- Ces deux choix sont obligatoires avant l’envoi de la demande.
- Les choix sont visibles dans le récapitulatif de demande et dans l’espace propriétaire de validation.
- La validation de la demande conserve exactement les choix soumis.
- Le secteur et les cycles deviennent la configuration pédagogique initiale de l’établissement.
- Le secteur général peut couvrir le primaire, le collège et/ou le lycée.
- Le secteur technique et professionnel couvre les cycles techniques de collège et/ou de lycée.
- Le secteur mixte autorise un parcours primaire général et des parcours secondaires généraux et/ou techniques sans fusionner leurs référentiels.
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
- `school_cycles` : ensemble non vide parmi `primaire`, `college`, `lycee`, sous réserve des règles de cohérence du secteur : `primaire` seul ou combiné avec les cycles généraux pour le secteur général ; collège/lycée pour le secteur technique ; pour le secteur mixte, le primaire est rattaché au parcours général et les cycles secondaires peuvent contenir les deux parcours.

Le type d’établissement historique peut rester présent pour compatibilité, mais ne doit plus servir à déduire le secteur ou les cycles. La validation serveur doit refuser les valeurs inconnues, les tableaux vides et les doublons.

## Contrôles et tests requis avant activation

1. Les combinaisons valides, y compris « général — primaire uniquement » et « mixte — primaire + secondaire technique », sont enregistrées sans perte.
2. Un établissement général proposant le primaire est correctement identifié comme tel dans le dossier, les listes et les écrans de validation.
3. Un établissement technique « collège et lycée » reste technique dans le dossier, les listes et les écrans de validation.
4. Le secteur mixte n’efface ni ne confond les parcours général et technique.
5. Une combinaison incohérente, comme un établissement purement technique déclarant un cycle primaire, est refusée ou orientée vers le secteur mixte si les deux parcours existent réellement.
6. Une demande incomplète ou contenant un secteur/cycle invalide est refusée côté serveur.
7. L’approbation copie les choix de la demande vers la configuration de l’établissement.
8. Les demandes et écoles historiques restent inchangées.
9. Les administrateurs d’école ne peuvent pas modifier rétroactivement ces attributs sensibles sans permission explicite et journalisation.
10. Les écrans et documents imprimés affichent le secteur et les cycles de façon cohérente.

## Déploiement prudent

Étapes obligatoires : audit complet des RPC et schémas réels, migration additive testée sur PostgreSQL isolé, tests des demandes et approbations, vérification RLS/grants, test de compatibilité des anciens clients, puis recette navigateur et mobile. Pas de déploiement production avant réussite de ces étapes.
