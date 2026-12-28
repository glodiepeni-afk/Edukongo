# Audit du journal existant et de la traçabilité des parcours élèves

> Audit en lecture seule et recommandation. Aucun changement de base, de politique RLS, de RPC, de donnée ni de déploiement.

## 1. Découverte importante : `edukongo_history` existe déjà

L'inventaire en lecture seule du schéma `public` montre une table `edukongo_history` déjà présente. Sa structure actuelle est :

| Colonne | Type | Contrainte |
|---|---|---|
| `id` | bigint | clé primaire |
| `school_id` | uuid | non nullable |
| `version` | bigint | non nullable |
| `data` | jsonb | non nullable |
| `changed_by` | uuid | nullable |
| `changed_at` | timestamptz | non nullable, défaut `now()` |

Cette table est un journal de versions du document JSONB de l'établissement. Elle ne constitue pas, à elle seule, un historique métier structuré par élève, année scolaire, inscription ou décision de conseil.

**Conséquence :** ne pas créer une seconde table générique de snapshots qui ferait double emploi. Conserver `edukongo_history` pour sa fonction de sauvegarde/versionnement, puis ajouter si nécessaire des entités métier séparées et reliées par des identifiants stables.

## 2. Ce que l'inventaire confirme

Les tables relationnelles actuelles comprennent notamment :

- `edukongo_schools` : identité et document JSONB de l'établissement, avec version optimiste ;
- `edukongo_history` : versions précédentes du document ;
- `edukongo_staff` et `edukongo_staff_classes` : personnel et affectations ;
- `edukongo_student_accounts` : compte de connexion élève ;
- `edukongo_parent_accounts` et `edukongo_parent_student_links` : comptes parents et liens parent-élève.

Les données pédagogiques principales (élèves, notes, présence, etc.) sont actuellement dans le JSONB de `edukongo_schools.data`, pas dans des tables relationnelles dédiées pour chaque domaine.

La table `edukongo_student_accounts` utilise une clé composée établissement/identifiant élève et impose l'unicité du compte utilisateur. L'identifiant métier de l'élève est du texte ; toute future table d'inscription ou de décision doit respecter ce type et ne pas supposer un UUID.

## 3. Observation de sécurité sur le journal de versions

L'audit ciblé confirme que RLS est activée sur `edukongo_history`, sans FORCE ROW LEVEL SECURITY. Aucune politique n'est définie sur cette table et les privilèges directs SELECT/INSERT/UPDATE/DELETE sont absents pour `anon` et `authenticated`. C'est une protection importante : les clients ordinaires ne disposent pas d'accès direct. Cela ne remplace pas la revue des rôles propriétaires, du service-role et des fonctions SECURITY DEFINER qui pourraient lire ou écrire le journal.

Avant toute nouvelle utilisation, vérifier en staging :
- RLS activée et FORCE ROW LEVEL SECURITY si compatible avec le modèle d'accès ;
- absence de droits directs `anon` et `authenticated` non nécessaires ;
- écriture via un chemin serveur contrôlé uniquement ;
- absence de lecture inter-établissements ;
- politique de conservation, capacité et restauration ;
- que `changed_by` correspond à l'acteur authentifié et non à une valeur libre fournie par le client.

Ne pas ajouter une politique de lecture directe simplement pour rendre le journal visible dans l'interface.

## 4. Architecture cible recommandée

### Garder séparés les deux besoins

1. **Versionnement technique du document :** `edukongo_history` conserve les snapshots JSONB utiles au retour arrière et à l'audit technique.
2. **Parcours scolaire métier :** tables spécifiques à créer seulement après validation :
   - années scolaires et périodes ;
   - inscriptions annuelles de l'élève ;
   - événements de parcours (inscription, passage, redoublement, orientation, transfert, sortie) ;
   - conseils, membres/participants et convocations ;
   - décisions individuelles validées ;
   - procès-verbaux et versions de bulletins.

Les décisions doivent référencer l'inscription annuelle et l'année concernée, pas uniquement le document JSONB courant.

### Identité et compatibilité

- Conserver l'identifiant élève texte déjà utilisé par `students[].id`, `grades[].sid`, `edukongo_student_accounts.student_id` et `edukongo_parent_student_links.student_id`.
- Ajouter un identifiant d'inscription distinct sans remplacer l'identifiant permanent de l'élève.
- Rattacher explicitement les notes nouvelles à une année ou inscription.
- Garder les notes legacy sans année dans une catégorie non attribuée.
- Ne pas copier automatiquement un dossier parent ou un lien parent lors d'un changement d'année.
- Maintenir les RPC et les anciennes versions du client pendant une transition progressive.

## 5. Risques à traiter avant migration

- Les snapshots JSONB et les données pédagogiques peuvent contenir des informations personnelles : ne pas les dupliquer inutilement dans les nouvelles tables.
- Les historiques existants ne doivent pas être interprétés comme preuve d'un passage ou d'un redoublement.
- Une migration qui transforme toutes les notes JSONB en lignes relationnelles doit être idempotente, vérifiable, réversible et ne jamais inventer l'année manquante.
- Les accès parent/élève doivent être limités aux inscriptions et bulletins autorisés, y compris après transfert.
- Les droits des membres du personnel doivent être vérifiés par établissement, affectation, fonction professionnelle et délégation ; la seule visibilité d'un écran n'autorise pas une RPC.

## 6. Tests exigés avant mise en œuvre

1. Un snapshot historique ne crée aucune décision ou inscription scolaire implicite.
2. L'identifiant texte élève est conservé à travers la migration.
3. Les comptes élève et les liens parent-élève restent cohérents.
4. Une note sans année reste non attribuée.
5. Les versions JSONB restent restaurables sans réécrire les événements métier.
6. Les comptes d'un autre établissement ne peuvent lire ni modifier les événements.
7. Les accès directs à `edukongo_history` sont refusés aux rôles non autorisés.
8. Les écritures concurrentes et reprises hors ligne ne dupliquent pas les décisions.
9. Une correction après clôture crée une trace supplémentaire au lieu d'effacer l'original.
10. Les tests utilisent une base PostgreSQL jetable, jamais les données de production.

## 7. Portée et prochaine étape

Cette PR documente l'existant et les exigences de sécurité. Elle ne crée aucune table, n'ajoute aucune politique, ne modifie aucun RPC et ne touche pas la production.

La prochaine étape technique doit être une proposition de schéma et de RPC dédiée aux années, inscriptions et conseils, accompagnée de tests PostgreSQL isolés et d'une revue RLS/GRANT. L'activation ne doit intervenir qu'après validation du modèle juridique applicable et recette en staging.
