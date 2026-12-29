# Service PHP de génération des documents EduKongo

Module isolé de génération de bulletins et reçus imprimables, compatible PHP 8.2+, sans dépendance externe.

## Compatibilité Cloudflare

EduKongo est actuellement déployé sur Cloudflare Workers, qui ne lance pas directement PHP. Ce module est donc un service séparé, prévu pour un hébergement PHP 8.2+. Il n'est pas activé dans l'application en production et ne remplace pas les modèles actuels HTML/CSS/JavaScript.

Une future intégration devra faire appeler ce service par le Worker côté serveur en HTTPS, après vérification de la session, du rôle, de l'établissement et des droits sur l'élève ou le paiement. Le jeton API reste secret côté serveur et ne doit jamais être envoyé au navigateur.

## Installation et test

- PHP 8.2 ou supérieur, ou Docker.
- Définir la variable d'environnement EDUKONGO_DOCUMENT_API_TOKEN avec un secret aléatoire.
- Configurer la racine web sur le dossier public/ ; garder src/ et tests/ hors de la racine publique.
- Test local : php services/php-documents/tests/run.php
- Construction de l'image depuis la racine du dépôt : docker build -f services/php-documents/Dockerfile -t edukongo-php-documents .
- Démarrage : docker run --rm -p 8080:80 -e EDUKONGO_DOCUMENT_API_TOKEN='secret-long-et-aleatoire' edukongo-php-documents
- Vérification : ouvrir /health.php ; l'API de génération reste protégée par jeton.

## API

POST /index.php avec Content-Type: application/json et Authorization: Bearer [secret].

Pour un bulletin, envoyer un JSON contenant type=bulletin et document avec school, student, school_year, term, program, remark, overall_average et subjects. Chaque matière contient name, assignments (exactement trois notes sur 20), composition, average (moyenne officielle calculée par EduKongo) et coefficient positif. Les valeurs average et overall_average doivent provenir du calcul métier officiel de l'application. Le service PHP ne calcule ni moyenne de matière, ni moyenne générale, ni coefficient pondéré ; il valide les valeurs destinées à l'affichage et les rend.

Les trois devoirs et la composition restent affichés individuellement. Une note ou une moyenne manquante rend le résultat incomplet et n'est jamais remplacée par zéro.

Pour un reçu, envoyer type=receipt et document contenant school, student et payment. payment.document_title permet de choisir un intitulé personnalisé (par exemple « Reçu partiel ») ; cette personnalisation ne change jamais le statut juridique du document. Le paiement contient amount strictement positif, currency, date, purpose, payer, method et éventuellement reference / transaction_reference.

La réponse contient le HTML dans le champ html. Le service ne stocke aucune donnée et ne confirme aucun paiement.

## Configuration des modèles

Le rendu accepte désormais `document.configuration`, au même format que les configurations produites par `src/document-configuration.mjs` :

```json
{
  "kind": "bulletin",
  "id": "bulletin-trimestriel",
  "label": "Bulletin du premier trimestre",
  "sections": ["identity", "grades", "summary", "attendance", "council", "signatures"],
  "fields": {
    "subject": true,
    "homework": true,
    "composition": true,
    "average": true,
    "weightedAverage": true,
    "coefficient": false,
    "appreciation": true
  },
  "labels": {
    "subject": "Matière",
    "average": "Moyenne officielle"
  }
}
```

Les rubriques et champs sont contrôlés par liste blanche côté PHP. Les rubriques désactivées et les colonnes désactivées ne sont pas rendues ; les libellés personnalisés sont échappés et limités en taille. Pour les bulletins, les sections disponibles couvrent identité, notes, synthèse, assiduité, conseil, signatures, notes des enseignants, examens, jury, matières générales/professionnelles, travaux pratiques et stage. Pour les reçus, elles couvrent établissement, numéro, payeur, élève, paiement, montant, cumul payé, solde, signatures, statut, frais, année scolaire, échéance et historique.

Les champs de style visuel enregistrés dans l'interface (par exemple orientation ou logo) ne sont pas encore interprétés par ce moteur ; ils ne modifient donc pas le rendu PHP. Les données spécifiques de sections complémentaires doivent être fournies par le Worker après autorisation et ne sont jamais récupérées directement par le service PHP.

## Règles métier et sécurité

- EduKongo reste l'unique source de calcul des moyennes officielles ; le rendu documentaire ne recalcule aucune note.
- Trois devoirs et une composition sont nécessaires selon le modèle d'évaluation configuré ; une note manquante reste incomplète.
- Les coefficients affichés doivent être strictement positifs ; la décision de passage reste humaine.
- Les reçus affichent « Saisie locale · non certifiée » et ne confirment aucun paiement Mobile Money ou bancaire.
- Les valeurs sont échappées avant insertion HTML.
- L'API exige un jeton, limite le corps à 256 Ko, n'accepte que POST et JSON, et désactive la mise en cache.
- Le jeton seul ne remplace jamais les contrôles de rôle, d'établissement et de propriété des données.
- Aucune clé Supabase service_role ne doit être transmise au navigateur ou à ce service.
