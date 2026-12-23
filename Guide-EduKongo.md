# EduKongo — appareils du directeur et du personnel

## Préparer le serveur

1. Un administrateur crée le projet Supabase et exécute **EduKongo-Supabase.sql**, **EduKongo-Equipe.sql**, puis **EduKongo-Inscriptions.sql** dans SQL Editor.
2. Il crée et confirme son compte Supabase. Il ajoute son identifiant à `edukongo_platform_admins` selon le commentaire en fin de `EduKongo-Inscriptions.sql`.
3. Le directeur choisit **Inscrire une école en ligne**, crée son compte, confirme son e-mail et envoie le nom de l’école.
4. L’administrateur utilise **Administration EduKongo** pour approuver ou refuser la demande. L’approbation crée l’école et associe le directeur sur le serveur.
5. Le directeur ouvre **Ouvrir une école existante**, se connecte et télécharge son école sur son appareil.

## Autoriser le personnel

1. Sur son appareil, le membre du personnel choisit **Connexion du personnel**. Il peut créer un compte serveur si les inscriptions Supabase sont activées. Il confirme son e-mail.
2. Le directeur ouvre **Personnel en ligne**, se connecte avec son mot de passe Supabase et attribue un rôle à l’adresse confirmée.
3. Le membre du personnel revient dans **Connexion du personnel**, saisit son e-mail et son mot de passe serveur, puis choisit son école si nécessaire.
4. Son espace s’ouvre directement après la connexion. Une première connexion en ligne enregistre une copie locale. Il utilise **Synchronisation** pour envoyer ses modifications et récupérer les données récentes.

## Accès par rôle

| Rôle | Données accessibles et modifications |
| --- | --- |
| Surveillant | Consulte les élèves et enregistre les présences. |
| Enseignant | Consulte les élèves, matières et notes, et saisit les notes et présences. |
| Secrétaire | Gère les inscriptions et consulte les données nécessaires aux bulletins. |
| Caissier | Consulte les élèves et gère les paiements. |
| Directeur | Gère les données de l’école et les accès du personnel en ligne. |

Les accès couvrent les classes de l’école. Les restrictions par classe ne sont pas configurées. Le serveur vérifie le rôle et l’école à chaque synchronisation.

## Fonctionnement local

Les données sont conservées dans le navigateur de chaque appareil. La synchronisation est manuelle et nécessite Internet. En cas de conflit de version, relancez la synchronisation après avoir vérifié les modifications. Un retrait d’accès empêche les prochaines synchronisations, mais une copie déjà téléchargée reste sur l’appareil. Protégez les appareils et effacez les copies locales lors d’un départ.

Les comptes locaux créés avec le code du personnel restent utilisables sur l’appareil concerné. Ils ne donnent pas accès au serveur sans attribution du rôle en ligne. Le personnel peut utiliser « Se connecter hors ligne » après une première connexion réussie, avec le mot de passe utilisé lors de cette connexion.
