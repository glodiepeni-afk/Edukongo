# Contrat d’intégration du service de documents EduKongo

**Statut :** spécification de préparation — aucune route Worker n'est encore connectée au service PHP.  
**Dépendance :** PR #36 et catalogue/configuration documentaire de la PR #34.  
**Règle :** ne pas activer l'intégration tant que les contrôles serveur et les tests de bout en bout ne sont pas présents.

## 1. Flux d'exécution attendu

1. L'interface demande au Worker de produire un document en fournissant uniquement l'identifiant du document, l'élève et la période concernés, ainsi que les options de présentation autorisées.
2. Le Worker authentifie la session à partir du mécanisme déjà utilisé par EduKongo. Il ne fait pas confiance à un rôle, un établissement, un montant ou une moyenne fournis par le navigateur.
3. Le Worker résout l'établissement depuis la session active et vérifie côté serveur le rôle, l'accès à la classe, l'accès à l'élève et les permissions documentaires.
4. Pour un bulletin, le Worker récupère les notes et les moyennes depuis les sources métier existantes, applique les règles d'évaluation officielles et construit le contenu final. Il ne prend jamais les moyennes du navigateur comme autorité.
5. Pour un reçu, le Worker charge un paiement existant. Il vérifie son établissement, son élève, son montant et son état auprès de la source de paiement. Une saisie en attente, une saisie manuelle ou une référence libre ne devient jamais une confirmation.
6. Le Worker appelle le service PHP en HTTPS avec le jeton serveur. Le jeton n'est jamais envoyé au navigateur.
7. Le Worker contrôle le statut et le format de la réponse, puis transmet le document au client avec des en-têtes empêchant la mise en cache.
8. Toute erreur d'autorisation est refusée avant l'appel PHP. Les journaux ne contiennent ni jeton, ni notes complètes, ni données personnelles inutiles.

## 2. Contrat de données bulletin

Le Worker construit le document à partir des données autorisées. Contrat attendu pour chaque matière :

- `name` : libellé officiel de la matière ;
- `assignments` : tableau ordonné de trois notes sur 20, selon le modèle d'évaluation réellement configuré ;
- `composition` : note de composition sur 20 ;
- `average` : moyenne officielle calculée par la logique métier EduKongo ;
- `coefficient` : coefficient officiel strictement positif.

Le document contient également l'identité de l'établissement et de l'élève, l'année scolaire, la période, le secteur/cycle, l'appréciation et la moyenne générale officielle.

Une note absente reste absente. Le service PHP affiche un résultat incomplet et ne remplace jamais une valeur manquante par zéro. Le service PHP ne calcule ni moyenne, ni rang, ni décision de passage.

### Configuration et modèles

Les modèles proposés dans `src/document-configuration.mjs` et `src/bulletin-templates.mjs` constituent la configuration de référence côté application. Avant l'intégration, un adaptateur Worker doit traduire ces configurations en options de rendu explicites.

- Les sections désactivées ne doivent pas apparaître.
- Les libellés personnalisés doivent être échappés et limités en longueur.
- Le modèle doit correspondre au pays, au secteur, au cycle et à la période de l'établissement.
- Un modèle non vérifié ne doit jamais être présenté comme un modèle officiellement homologué.
- Les modèles techniques doivent pouvoir distinguer matières générales, matières professionnelles, travaux pratiques et stage lorsque ces données existent réellement.
- Ne jamais inventer un rang, une compétence, un stage ou une note pour remplir une maquette.

Le moteur PHP actuel produit une maquette générique et ne consomme pas encore directement toutes les sections et options des configurations JavaScript. Il ne faut donc pas annoncer la personnalisation complète comme intégrée tant que l'adaptateur et ses tests ne sont pas réalisés.

## 3. Contrat de données reçu

Le reçu doit être construit depuis un enregistrement de paiement existant et vérifié. Les états métier restent distincts :

| État de la source | Traitement documentaire |
|---|---|
| En attente / pending | Accusé de saisie ou reçu provisoire clairement non certifié |
| Confirmé par une source autorisée | Reçu confirmé uniquement si un numéro officiel/serveur existe |
| Annulé / refusé | Aucun reçu confirmant un encaissement |
| Paiement manuel non vérifié | Saisie locale non certifiée, jamais une quittance |

Une quittance de solde nécessite un paiement confirmé, une référence serveur et la preuve que le solde exigible est nul selon les données financières de l'établissement. Le rendu PHP actuel est volontairement limité à la mention « saisie locale · non certifiée » : il ne doit pas être utilisé pour fabriquer une quittance confirmée.

## 4. Sécurité obligatoire du Worker

- Autorisation côté serveur pour chaque requête, avec contrôle de l'établissement et de l'élève.
- Pour les enseignants : contrôle de la classe ET de la matière attribuées, pas seulement du rôle « enseignant ».
- Pour les personnels administratifs : contrôle des permissions de consultation/édition des documents.
- Pas de secret dans le JavaScript, les réponses, les journaux ou les paramètres d'URL.
- Pas d'appel PHP direct depuis le navigateur.
- Pas de clé Supabase `service_role` dans le service PHP.
- Limitation de taille, validation stricte des champs et limitation de fréquence côté Worker.
- Aucun cache partagé pour les documents nominatifs.
- Aucun stockage permanent dans le service PHP.
- Une erreur de synchronisation ou une donnée locale non confirmée ne doit pas être interprétée comme une preuve.

## 5. Tests d'intégration avant activation

Les tests doivent couvrir au minimum :

1. utilisateur non connecté : refus ;
2. enseignant sans affectation à la classe : refus ;
3. enseignant affecté à la classe mais pas à la matière : refus ;
4. élève d'un autre établissement : refus ;
5. identifiant de paiement d'un autre établissement : refus ;
6. bulletin avec note manquante : résultat incomplet, jamais zéro ;
7. bulletin technique : sections pratiques uniquement si les données existent ;
8. reçu manuel en attente : mention non certifiée ;
9. paiement confirmé sans référence serveur : aucune quittance ;
10. paiement confirmé avec solde restant : reçu, pas quittance de solde ;
11. XSS dans les noms, appréciations, libellés et coordonnées : contenu échappé ;
12. service PHP indisponible ou jeton invalide : erreur contrôlée, sans fuite de secret ;
13. deux établissements différents : aucune donnée croisée ;
14. aucun document personnel mis en cache par un proxy.

## 6. Conditions de mise en service

L'intégration nécessite un hébergement PHP 8.2+ disponible en HTTPS, un secret distinct configuré dans les variables du Worker, des tests de bout en bout réussis et un mécanisme de désactivation rapide. Aucun hébergement payant, secret, migration de base ou déploiement de production n'est créé par cette spécification.

Tant que ces conditions ne sont pas réunies, EduKongo conserve ses parcours documentaires existants. La PR #36 reste un moteur isolé et non une fonctionnalité active en production.
