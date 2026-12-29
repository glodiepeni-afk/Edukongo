

## 10. Confirmation des RPC actives et contrôle de sécurité

Une nouvelle lecture de `pg_get_functiondef` le 29 décembre confirme les comportements suivants dans la base active :

- `edukongo_staff_manage(p_school,p_email,p_role)` vérifie l'administrateur via `edukongo_school_admins`, recherche un compte confirmé, interdit de promouvoir un administrateur scolaire comme membre du personnel et accepte les rôles Enseignant, Surveillant, Secrétaire ou Caissier. Lors d'une révocation (`p_role IS NULL`), elle supprime le membre de `edukongo_staff` **et** ses appareils dans `edukongo_platform_devices`. La nouvelle logique d'affectation doit conserver ces effets et la cascade des affectations.
- `edukongo_staff_read(p_school)` vérifie l'appartenance du membre et l'accès abonnement via `edukongo_school_access_check`, mais renvoie actuellement tous les élèves à tous les rôles du personnel. Enseignant, Surveillant et Secrétaire reçoivent les présences générales et par matière ; Enseignant et Secrétaire reçoivent toutes les notes, matières et données enseignants ; Caissier reçoit les paiements.
- `edukongo_staff_write(p_school,p_version,p_patch)` vérifie le rôle et l'abonnement, autorise des collections entières selon le rôle, puis fusionne `p_patch` dans `edukongo_schools.data` si la version globale correspond. Pour Enseignant, les collections autorisées sont `grades`, `attendance`, `subjectAttendance` et `subjects`. Il n'existe pas de contrôle par élève, classe ou matière dans cette fonction.

Les trois fonctions sont `SECURITY DEFINER` avec `search_path = ''`. Les nouvelles fonctions devront qualifier explicitement les objets (`public.*`, `auth.*`), vérifier l'identité et le périmètre dans le corps, et limiter explicitement EXECUTE. Un simple GRANT à `authenticated` ne constitue pas une autorisation métier.

### Résultat des Security Advisors

Le contrôle Supabase du 29 décembre remonte un avertissement `auth_leaked_password_protection` : la protection contre les mots de passe compromis est désactivée. Il remonte également des fonctions `SECURITY DEFINER` exécutables par `authenticated`, dont plusieurs fonctions de personnel, d'abonnement et d'administration. Ce signal est un inventaire de surface d'exécution, pas la preuve que chaque fonction est exploitable : chaque fonction doit être examinée selon son contrôle interne, ses données retournées et son besoin d'exposition.

**Action séparée à prévoir :** examiner l'activation de la protection des mots de passe compromis dans les paramètres Auth, après vérification de l'impact sur les comptes existants et le parcours de connexion. Ne pas modifier les paramètres Auth ni révoquer globalement les RPC existantes dans cette étape.

### Conséquence pour l'implémentation

Ne pas modifier `edukongo_staff_manage`, `edukongo_staff_read` ou `edukongo_staff_write` en place. Ajouter d'abord les RPC versionnées, conserver l'ancienne lecture/écriture pour les autres rôles, puis faire basculer uniquement les enseignants après validation complète. La révocation existante doit rester atomique et continuer à supprimer les appareils liés.
