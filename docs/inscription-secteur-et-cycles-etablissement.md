# Secteur d’enseignement, cycles et pages dédiées à l’inscription

## Décision fonctionnelle

À la création d’une demande d’établissement, le responsable choisit deux dimensions indépendantes :

1. **Secteur d’enseignement**
   - général ;
   - technique et professionnel ;
   - mixte (général + technique et professionnel).

2. **Cycles effectivement proposés**
   - primaire uniquement (parcours général) ;
   - collège uniquement ;
   - lycée uniquement ;
   - primaire + collège ;
   - collège + lycée ;
   - primaire + collège + lycée.

Le primaire appartient exclusivement au parcours général. Un établissement technique/professionnel peut proposer le collège, le lycée ou les deux, mais le primaire ne lui est jamais attribué par défaut. Un établissement mixte peut déclarer des cycles généraux et techniques distincts, y compris les deux secteurs au même niveau si l’établissement les offre réellement.

Les choix ne doivent pas être déduits les uns des autres. Un établissement peut donc être général avec collège uniquement, général avec lycée uniquement, technique avec collège uniquement, technique avec lycée uniquement, ou technique avec collège et lycée.

## Pages et écrans dédiés à chaque choix

L’inscription ne doit pas être un formulaire unique qui affiche indistinctement tous les champs. Elle doit guider le responsable à travers des pages/étapes dédiées, avec un contenu adapté au choix effectué :

1. **Page « Secteur de l’établissement »** : trois grandes cartes sélectionnables — Général, Technique et professionnel, Mixte — chacune avec une courte explication et un exemple. Le choix est obligatoire.
2. **Page « Cycles proposés »** : affiche uniquement les cycles compatibles avec le secteur choisi. Les cycles sont sélectionnables indépendamment ; collège seul et lycée seul doivent toujours être possibles. Le bouton Continuer reste désactivé tant qu’aucun cycle valide n’est sélectionné.
3. **Page dédiée « Parcours général »** : apparaît pour un établissement général ou mixte qui a sélectionné un ou plusieurs cycles généraux. Elle configure uniquement les niveaux généraux déclarés : primaire, collège et/ou lycée.
4. **Page dédiée « Parcours technique et professionnel »** : apparaît pour un établissement technique ou mixte qui a sélectionné un ou plusieurs cycles techniques. Elle configure uniquement les cycles techniques collège et/ou lycée et les éléments propres à ce parcours (séries/filières, ateliers, travaux pratiques et stages lorsque pertinents).
5. **Pages de configuration par cycle réellement choisi** :
   - **Primaire** : niveaux/classes du primaire, organisation des apprentissages et matières adaptées ;
   - **Collège** : classes/niveaux du collège, et, selon le parcours, matières générales ou filières techniques ;
   - **Lycée** : classes/niveaux du lycée, et, selon le parcours, séries générales ou filières techniques/professionnelles.
   Une page de cycle peut présenter des sous-sections séparées « Général » et « Technique » si les deux parcours existent dans ce même cycle. Ne jamais mélanger leurs séries, matières ou ateliers.
6. **Page « Récapitulatif et confirmation »** : affiche clairement le secteur, chaque parcours, les cycles exacts et les options choisies avant l’envoi. Le même récapitulatif doit être visible dans l’espace propriétaire lors de l’examen et de la validation de la demande.

Règles de navigation :
- seules les pages correspondant aux choix précédents sont affichées ; aucune page vide ou sans rapport ne doit être imposée ;
- retour à l’étape précédente possible sans perdre les choix déjà saisis ;
- si le secteur ou les cycles sont modifiés, les seules configurations devenues incompatibles sont signalées et demandent confirmation avant suppression ;
- conserver un brouillon local/hors ligne et synchroniser les choix sans doublons ;
- l’affichage doit être responsive, utilisable au tactile et accessible sur téléphone, tablette et ordinateur ;
- afficher une progression claire (étape actuelle / étapes restantes), des intitulés simples et des messages d’erreur compréhensibles ;
- aucune demande ne peut être envoyée avec un secteur, un cycle ou un parcours incohérent.

## Combinaisons et pages attendues

| Choix d’établissement | Pages de parcours/cycle à présenter |
|---|---|
| Général — primaire seul | Général → Primaire |
| Général — collège seul | Général → Collège général |
| Général — lycée seul | Général → Lycée général |
| Général — primaire + collège | Général → Primaire → Collège général |
| Général — collège + lycée | Général → Collège général → Lycée général |
| Technique — collège seul | Technique → Collège technique |
| Technique — lycée seul | Technique → Lycée technique |
| Technique — collège + lycée | Technique → Collège technique → Lycée technique |
| Mixte — primaire général + collège général | Général → Primaire + Collège général |
| Mixte — primaire général + lycée technique | Général → Primaire ; Technique → Lycée technique |
| Mixte — collège général + lycée technique | Collège général ; Lycée technique |
| Mixte — collège général et technique | Collège général et Collège technique, dans deux sous-sections distinctes |
| Mixte — lycée général et technique | Lycée général et Lycée technique, dans deux sous-sections distinctes |

Cette liste constitue des exemples, pas une liste fermée : les responsables déclarent uniquement les parcours réellement proposés par leur établissement.

## Règles de création

- Le secteur et au moins un parcours/cycle sont obligatoires avant l’envoi.
- Les choix sont visibles dans le récapitulatif de demande et dans l’espace propriétaire de validation.
- L’approbation copie exactement les choix soumis vers la configuration initiale de l’établissement.
- Les structures, séries, matières, ateliers, stages, emplois du temps, conseils et bulletins proposés ensuite dépendent du parcours et des cycles déclarés.
- Ne pas proposer automatiquement des classes ou matières non pertinentes.
- Un établissement mixte conserve des référentiels général et technique distincts, même lorsqu’ils partagent un même cycle.

## Compatibilité et préservation

L’inventaire du code montre deux parcours distincts :
- inscription cloud par `edukongo_request_school`, actuellement appelée avec `p_name`, `p_school_type` et `p_manager_title` ;
- création locale/hors ligne, qui enregistre actuellement `schoolType` dans le dossier local.

L’inventaire SQL confirme l’existence de `edukongo_school_requests`, mais la définition exploitable du RPC `edukongo_request_school` et le flux complet d’approbation doivent encore être audités avant toute modification. Il serait dangereux de supposer que le RPC accepte déjà de nouveaux paramètres ou de changer sa signature à l’aveugle.

En conséquence :
- aucune migration ni modification de production n’est autorisée par ce document ;
- ne pas remplacer les valeurs historiques de `school_type` ;
- ajouter les nouveaux champs de manière additive, après inspection du RPC réel, de la table de demandes, du RPC d’approbation et du modèle de données de l’établissement ;
- conserver les anciennes demandes et les établissements existants sans reclassement automatique ;
- les valeurs historiques inconnues restent inchangées et sont présentées comme « à confirmer », jamais interprétées automatiquement.

## Contrat de données cible

Le modèle doit distinguer les parcours, et non stocker uniquement une liste de cycles qui ferait perdre la distinction dans les établissements mixtes :

- `education_sector` : `general`, `technical`, `mixed` ;
- `general_cycles` : tableau éventuellement vide parmi `primaire`, `college`, `lycee` ;
- `technical_cycles` : tableau éventuellement vide parmi `college`, `lycee`.

Contraintes :
- secteur `general` : au moins un `general_cycles`, `technical_cycles` vide ;
- secteur `technical` : au moins un `technical_cycles`, `general_cycles` vide ;
- secteur `mixed` : au moins un parcours général et un parcours technique, chaque tableau décrivant seulement les cycles réellement proposés ;
- aucun cycle inconnu, doublon ou valeur incohérente ;
- le primaire ne peut apparaître que dans `general_cycles`.

Le type historique `school_type` peut rester présent pour compatibilité, mais ne sert plus à déduire automatiquement le secteur ou les parcours. La validation doit être côté serveur, pas seulement dans l’interface.

## Contrôles et tests requis avant activation

1. Chaque secteur mène aux pages adaptées et masque les pages incompatibles.
2. Général — primaire seul, collège seul et lycée seul sont tous possibles.
3. Technique — collège seul, lycée seul et collège + lycée sont tous possibles.
4. Mixte conserve les parcours général et technique séparés, y compris au même cycle.
5. Le primaire n’est accepté que dans le parcours général.
6. Retour/avance et changement de choix ne perdent pas silencieusement les données.
7. Une combinaison invalide, un tableau vide requis, un doublon ou un cycle inconnu est refusé côté serveur.
8. La demande cloud et le brouillon hors ligne conservent les mêmes choix.
9. L’approbation copie les parcours exacts de la demande vers l’établissement.
10. Les établissements et demandes historiques restent inchangés.
11. Les administrateurs d’école ne peuvent pas modifier rétroactivement ces attributs sensibles sans permission explicite et journalisation.
12. Les pages, listes, exports et documents imprimés affichent le secteur, les parcours et les cycles de façon cohérente.
13. Tests responsive et tactiles sur les écrans téléphone, tablette et ordinateur, puis recette réelle navigateur/mobile.

## Déploiement prudent

Étapes obligatoires : audit complet des RPC et schémas réels, migration additive testée sur PostgreSQL isolé, tests des demandes et approbations, vérification RLS/grants, test de compatibilité des anciens clients, puis recette navigateur et mobile. Pas de déploiement production avant réussite de ces étapes.
