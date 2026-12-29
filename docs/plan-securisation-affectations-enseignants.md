# Plan de sécurisation des affectations du personnel

**Statut : conception vérifiable — non déployée.** Ce document décrit le contrat cible avant toute modification des RPC actives. Il s'appuie sur l'audit SQL en lecture seule du 29 décembre 2026 et sur les structures réellement utilisées dans `index.html`.

## 1. Décision de sécurité

Ne pas ajouter une simple condition dans l'interface et ne pas filtrer uniquement la réponse de lecture. Le modèle actuel télécharge un snapshot puis renvoie des collections entières dans `p_patch`. Filtrer la lecture tout en gardant l'écriture par remplacement de collection pourrait effacer des notes, présences ou élèves invisibles pour l'enseignant.

Le chantier doit donc être livré comme une migration coordonnée serveur + client, avec API versionnée, tests croisés et période de compatibilité. Tant que ce paquet n'est pas prêt et testé sur une base isolée, les RPC actuelles restent intactes.

## 2. Données confirmées

- `edukongo_staff` : clé primaire `(school_id,user_id)`, rôle contrôlé par contrainte.
- `edukongo_staff_classes` : clé primaire `(school_id,user_id,cls)`, clé étrangère composite vers `edukongo_staff` avec suppression en cascade, RLS activé, zéro ligne au dernier audit.
- L'origine historique de `edukongo_staff_classes` n'est pas établie par les dix migrations actuellement enregistrées. Ne pas prétendre connaître son script d'origine et ne pas recréer cette table.
- Aucun stockage de matières affectées n'a été confirmé.
- `students` est un tableau d'objets avec `id` et `cls`.
- `grades` est un tableau d'objets indexés fonctionnellement par `sid + term + subject`. Les notes récentes portent `devoirs`, `composition`, `coef`; les anciennes peuvent porter `note`.
- `attendance` est un objet `date -> student_id -> boolean`.
- `subjectAttendance` est un objet `date|classe|matière -> student_id -> boolean`.
- Les matières proposées à la saisie viennent de `subjects[classe]`, mais les écoles techniques et mixtes peuvent avoir des programmes spécifiques.

## 3. Modèle d'affectation cible

1. Réutiliser `edukongo_staff_classes` comme relation d'affectation des classes, après récupération de son script d'origine et vérification de sa compatibilité.
2. Ajouter une relation enfant de matières (nom de travail `edukongo_staff_subjects`) rattachée à `(school_id,user_id,cls)`, avec clé unique `(school_id,user_id,cls,subject)`. La matière doit être une valeur exacte présente dans le programme de cette classe au moment de l'affectation.
3. Aucun accès implicite : nouveau professeur = aucune classe et aucune matière jusqu'à validation explicite du directeur.
4. Changement de rôle, retrait du personnel ou retrait d'une affectation invalide immédiatement les droits concernés côté serveur. Les données pédagogiques historiques ne sont jamais supprimées.
5. Le directeur peut attribuer plusieurs classes et plusieurs matières par classe. Les matières du programme ne sont jamais présumées identiques entre établissements.

## 4. Contrat d'API cible (noms provisoires)

Les nouveaux RPC doivent être séparés des fonctions actuelles pendant la transition.

### Gestion réservée au directeur

- `edukongo_staff_assign_class_v2(p_school,p_email,p_cls,p_enabled)`
- `edukongo_staff_assign_subject_v2(p_school,p_email,p_cls,p_subject,p_enabled)`
- `edukongo_staff_assignments_v2(p_school)`

Chaque appel vérifie sur le serveur : `auth.uid()`, appartenance à `edukongo_school_admins`, existence du personnel dans la même école, rôle Enseignant, classe présente dans les données de l'école, matière présente dans `data.subjects[classe]`, limites de longueur et valeurs non vides. Les fonctions sont `SECURITY DEFINER`, `search_path = ''`, EXECUTE révoqué à `PUBLIC` et `anon`, puis accordé uniquement à `authenticated`. Les tables d'affectation restent sans privilèges directs pour les clients.

### Lecture pédagogique filtrée

- `edukongo_teacher_read_v2(p_school)` vérifie d'abord l'appartenance, puis `edukongo_school_access_check`.
- Le serveur ne renvoie à l'enseignant que les élèves des classes attribuées, les notes dont `sid` appartient à ces élèves ET dont `subject` est attribuée pour la classe, les présences de ces élèves, et les seules matières affectées.
- Les événements ne sont visibles que selon leur classe et les règles de validation existantes.
- Les champs de profil strictement nécessaires à l'affichage peuvent être renvoyés, sans coordonnées ou informations financières inutiles.
- Les rôles Secrétaire, Caissier et Surveillant gardent leurs périmètres métiers propres ; ils ne doivent pas hériter du filtre enseignant ni recevoir des collections inutiles.

### Écriture pédagogique ciblée

- `edukongo_teacher_write_v2(p_school,p_version,p_operations)` reçoit une liste d'opérations atomiques, jamais un tableau complet à remplacer.
- Opérations minimales : enregistrer/mettre à jour une note pour un élève, une période et une matière ; modifier une présence pour une date et un élève ; modifier une présence par matière pour une date, classe, matière et élève.
- Pour chaque opération, le serveur revalide l'affectation active, l'appartenance de l'élève à la classe, la matière autorisée, la période, les formats et les bornes de notes. Une requête contenant une seule opération non autorisée est rejetée entièrement.
- Une note est identifiée par `sid + term + subject`. L'écriture conserve les champs historiques non ciblés et n'efface pas une ancienne note par omission.
- La présence générale et la présence par matière restent deux domaines distincts.
- Les opérations sont appliquées dans une transaction, avec verrouillage/version optimiste au niveau de l'école. Les conflits renvoient un code explicite et n'écrasent aucune autre modification.
- Les événements/sujets soumis au directeur restent sur leur API dédiée ; ils ne doivent pas être réintroduits dans une collection globale modifiable par le professeur.

## 5. Matrice de permissions attendue

| Domaine | Directeur | Enseignant | Surveillant | Secrétaire | Caissier |
|---|---|---|---|---|---|
| Affectations du personnel | Gérer | Aucun accès | Aucun accès | Aucun accès | Aucun accès |
| Élèves | Tous | Classes affectées seulement | Selon périmètre de surveillance | Gestion administrative | Identité minimale nécessaire à l'encaissement |
| Notes | Toutes | Matières + classes affectées | Aucun accès | Consultation seulement si métier confirmé | Aucun accès |
| Présences générales | Toutes | Élèves des classes affectées | Périmètre défini par direction | Selon besoin administratif | Aucun accès |
| Présences par matière | Toutes | Matières + classes affectées | Aucun accès | Aucun accès | Aucun accès |
| Paiements | Toutes | Aucun accès | Aucun accès | Selon besoin confirmé | Paiements uniquement |
| Paramètres et programme | Gérer | Lecture minimale du programme affecté | Aucun accès | Lecture minimale | Aucun accès |

Toute extension du périmètre d'un rôle doit être justifiée par une fonction métier et un test dédié. Les restrictions de navigation locales ne sont jamais considérées comme un contrôle d'accès.

## 6. Adaptation client obligatoire

Le client actuel fait `staff_read`, fusionne des snapshots complets et envoie des collections entières. Le nouveau client enseignant doit :
1. charger le snapshot filtré via `edukongo_teacher_read_v2` ;
2. garder une base locale limitée à ce périmètre ;
3. produire des opérations ciblées au lieu de remplacer `grades`, `attendance`, `subjectAttendance` ou `subjects` ;
4. afficher clairement une révocation d'affectation et purger les données pédagogiques devenues hors périmètre du cache actif après confirmation de synchronisation ;
5. refuser les écritures hors ligne si l'affectation n'a pas pu être revalidée récemment, ou les mettre en attente sans les présenter comme synchronisées ;
6. préserver le format historique des notes et la compatibilité des bulletins.

Ne pas utiliser le cache local comme preuve d'une autorisation encore valide.

## 7. Tests bloquants avant activation

### Accès positif
- Enseignant A affecté à la classe A et matière Mathématiques : lit et écrit les notes autorisées.
- Plusieurs classes et matières affectées : chacune fonctionne indépendamment.
- Enseignant affecté à deux matières dans une classe : aucune troisième matière visible ni modifiable.

### Accès négatif
- Même école, autre classe ; même classe, autre matière ; élève d'une autre classe ; autre école ; utilisateur non connecté ; membre révoqué ; enseignant dont l'affectation vient d'être retirée.
- Modification directe de l'appel RPC depuis le navigateur, sans passer par l'interface.
- Mélange dans une même transaction d'une opération permise et d'une opération interdite : aucune opération ne doit être enregistrée.

### Intégrité et concurrence
- Une écriture de note ne supprime aucune autre note.
- Une absence générale ne modifie pas la présence par matière.
- Une absence de note n'est jamais transformée en zéro.
- Une ancienne note `note` reste lisible ; l'enregistrement d'une nouvelle évaluation ne détruit pas les métadonnées historiques.
- Deux appareils modifient des élèves ou matières différents : les deux changements survivent.
- Deux appareils modifient la même note : conflit explicite, aucun écrasement silencieux.
- Révocation pendant qu'un appareil est hors ligne : l'appareil ne peut pas resynchroniser les opérations interdites.
- Établissements général, technique et mixte avec programmes différents.

### Rôles voisins et non-régression
- Le caissier ne reçoit ni notes ni présences.
- Le surveillant ne reçoit ni notes ni paiements.
- Le secrétaire ne reçoit pas les données de paiement complètes si elles ne sont pas nécessaires.
- Les directeurs, bulletins, reçus, abonnements, invitations, appareils et synchronisation existants restent fonctionnels.

## 8. Déploiement progressif et retour arrière

1. Sauvegarde et export du schéma actif ; récupération de l'origine de `edukongo_staff_classes`.
2. Déploiement des nouvelles tables/RPC sans retirer ni modifier les anciennes fonctions.
3. Tests SQL isolés avec comptes et écoles fictifs, puis tests client de bout en bout.
4. Pilote avec un établissement volontaire, comptes enseignants dédiés et affectations explicites.
5. Comparaison des résultats, audit des refus, tests multi-appareils et vérification des bulletins.
6. Activation progressive du nouveau client enseignant.
7. Après période de stabilité seulement, retrait des anciennes écritures larges pour les enseignants.
8. Retour arrière : désactiver le nouveau client, rétablir le client précédent et conserver les anciennes RPC tant que la migration n'est pas irréversible. Aucune suppression de données pédagogiques.

## 9. État et limites au 29 décembre 2026

- Audit des RPC actives et des migrations : effectué en lecture seule.
- Table d'affectation de classes : présente, vide, origine historique à retrouver.
- Table d'affectation de matières : non confirmée.
- Nouveau SQL : pas encore écrit comme migration exécutable, car le script d'origine de la table et les fonctions d'invitation/révocation doivent être consolidés avant de figer les contraintes.
- Client : snapshot et remplacement de collections confirmés ; opérations ciblées non implémentées.
- Aucun changement Supabase, aucune donnée modifiée, aucun déploiement.

**Critère de sortie :** pas d'activation tant que les tests d'accès négatif, l'intégrité des écritures et les scénarios multi-appareils ne sont pas verts sur l'ensemble serveur + client.
