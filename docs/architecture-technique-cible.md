# Architecture technique cible — EduKongo

**Statut :** cible progressive, non déployée.  
**Principe directeur :** moderniser par étapes vérifiables, sans réécriture globale et sans perte de données.

## 1. Choix technologiques

| Domaine | Technologie retenue | Responsabilité |
|---|---|---|
| Application web | TypeScript (cible), JavaScript existant pendant la transition | Interface, navigation, règles applicatives côté client et expérience mobile |
| Compilation | Vite | Construction et optimisation des ressources web |
| API / exécution web | Cloudflare Workers | Authentification de session, autorisation, validation des entrées et orchestration |
| Données | PostgreSQL via Supabase | Données multi-établissements, contraintes, politiques RLS et fonctions SQL |
| Documents spécialisés | PHP 8.2+ isolé | Rendu des bulletins, reçus et documents imprimables, uniquement après intégration sécurisée |
| Tests | Node.js test runner + tests PHP | Régressions, règles métier, sécurité et rendu documentaire |

TypeScript est le langage cible du code applicatif, mais le dépôt contient encore un point d'entrée HTML/JavaScript historique et un script de compilation qui extrait ses scripts et styles. Il serait imprudent de convertir ce fichier massif en une seule opération.

## 2. Répartition stricte des responsabilités

### Interface TypeScript / JavaScript
- Affiche les écrans et collecte les actions des utilisateurs.
- Ne contient aucun secret serveur.
- Ne décide jamais seule qu'un utilisateur est directeur, enseignant, élève ou administrateur.
- Ne considère pas une donnée locale comme une preuve de synchronisation ou de paiement.

### Cloudflare Worker
- Vérifie la session et l'identité.
- Détermine l'établissement actif et vérifie que l'utilisateur y a accès.
- Vérifie le rôle et les autorisations pour chaque opération sensible.
- Valide les données reçues et limite les opérations aux ressources autorisées.
- Conserve les secrets côté serveur.
- Appelle éventuellement le service PHP après ces contrôles, jamais directement depuis le navigateur.

### Supabase / PostgreSQL
- Reste la source de vérité des données partagées.
- Applique les contraintes et politiques RLS appropriées.
- Isole les données par établissement.
- Les changements de schéma doivent être versionnés, relus et testés avant toute application en production.

### Service PHP des documents
- Ne devient pas une seconde application métier.
- Reçoit uniquement un contenu documentaire déjà autorisé et validé par le Worker.
- Ne reçoit jamais de clé Supabase service_role.
- Ne devient pas une source parallèle de calcul des moyennes ou de confirmation de paiements.
- Le calcul officiel des résultats doit rester unique et documenté dans EduKongo. Le moteur PHP doit recevoir les résultats calculés par la source métier officielle plutôt que réinventer une formule concurrente.
- Un reçu de saisie locale ne doit jamais être présenté comme une confirmation bancaire ou Mobile Money.

## 3. Migration progressive vers TypeScript

### Étape A — Stabiliser le comportement actuel
1. Conserver le point d'entrée et le processus de compilation Vite existants.
2. Maintenir les tests de navigation, synchronisation, documents et calculs.
3. Ajouter des tests avant toute extraction de logique métier.
4. Ne modifier ni les formats historiques des données ni les migrations de base dans le cadre d'une simple conversion de langage.

### Étape B — Extraire les modules JavaScript indépendants
1. Identifier les fonctions pures et les règles métier sans dépendance au DOM.
2. Les extraire dans des modules dédiés sans changer leur comportement.
3. Tester chaque module et comparer les résultats avec les fonctions historiques.
4. Garder l'interface HTML et les intégrations existantes fonctionnelles.

### Étape C — Convertir module par module en TypeScript
1. Ajouter TypeScript à l'outillage seulement avec une modification coordonnée du manifeste et du fichier de verrouillage des dépendances.
2. Commencer par les fonctions pures et les contrats de données les mieux connus.
3. Activer le contrôle strict progressivement, sans masquer les erreurs avec des conversions forcées.
4. Garder des frontières explicites pour les données anciennes ou incomplètes.
5. Convertir les modules d'interface seulement après stabilisation des contrats métier.

### Étape D — Généraliser après validation
- Tous les nouveaux modules applicatifs sont écrits en TypeScript.
- Les modules JavaScript historiques sont convertis lorsqu'ils sont touchés et couverts par des tests.
- Aucun grand remplacement de `index.html` n'est autorisé uniquement pour atteindre un pourcentage de TypeScript.

## 4. Contrats métier à protéger

- **Multi-établissements :** chaque lecture et écriture sensible est liée à un établissement autorisé.
- **Rôles :** les autorisations sont vérifiées côté serveur, pas seulement en masquant des boutons.
- **Notes :** trois devoirs et une composition selon le modèle d'évaluation configuré ; une note manquante reste incomplète et n'est jamais transformée en zéro.
- **Moyennes :** une seule formule métier officielle ; le rendu documentaire ne recalcule pas indépendamment les résultats.
- **Paiements :** une saisie manuelle, un reçu local et une confirmation du prestataire sont trois états distincts.
- **Synchronisation :** ne jamais remplacer aveuglément une collection complète avec une vue partielle ou filtrée.
- **Compatibilité :** préserver les anciennes données et les établissements existants ; toute évolution de schéma doit prévoir une stratégie de migration et de retour arrière.

## 5. Conditions obligatoires avant mise en production

- Tests automatisés réussis sur les fonctionnalités touchées et tests de non-régression.
- Vérification de l'isolation entre deux établissements distincts.
- Vérification des permissions pour chaque rôle et des accès refusés.
- Aucun secret dans le bundle navigateur, les journaux ou les réponses API.
- Vérification des scénarios hors ligne, de reprise et de conflits de synchronisation.
- Vérification des calculs de notes et des états de paiement sur des cas complets et incomplets.
- Pour le service PHP : hébergement PHP 8.2+ réellement disponible, authentification Worker-à-service, limites réseau, secrets configurés côté serveur et tests de bout en bout.
- Déploiement progressif avec possibilité de désactivation et retour arrière.

## 6. Ce qui n'est pas autorisé par cette feuille de route

- Réécrire toute l'application en React, Next.js ou un autre framework sans bénéfice démontré.
- Remplacer Cloudflare Workers ou Supabase sans étude de coût, compatibilité et migration.
- Brancher le moteur PHP directement au navigateur.
- Appliquer automatiquement des migrations SQL en production.
- Modifier ou supprimer des données existantes pour simplifier les nouveaux types.
- Déclarer une fonctionnalité opérationnelle tant qu'elle n'a pas été intégrée et testée dans l'environnement réel.

## 7. Prochaine tranche de travail

La prochaine tranche technique doit commencer par un inventaire des fonctions JavaScript existantes et de leurs dépendances, puis isoler une première fonction métier pure avec tests de caractérisation. Le premier candidat doit être choisi après inspection du code réel, pas supposé à l'avance.
