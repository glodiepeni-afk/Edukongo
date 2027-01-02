# Audit de conservation des sauvegardes et restaurations — 2 janvier 2027

## Périmètre et précaution

Audit en lecture seule du parcours d'export, d'import, de fusion et de synchronisation présent dans la branche de travail des bulletins au moment de l'audit. Cette note est isolée dans une branche distincte afin de ne pas modifier le travail en cours sur la branche des bulletins.

Aucune donnée réelle n'a été importée, fusionnée, supprimée ou réécrite. Aucun déploiement ni aucune migration n'a été exécuté.

## Contrôles déjà présents

- Les fichiers importés sont analysés et validés avant le filtrage des données enseignant ou la fusion.
- Les sauvegardes chiffrées utilisent le format AES-GCM de l'application et doivent être déverrouillées avant lecture.
- Les pièces jointes des paiements, incidents et événements sont limitées par type et taille, et leur contenu Base64 ainsi que la taille déclarée sont contrôlés.
- Les pièces jointes SVG sont refusées.
- Les conflits d'identité de paiement et les doublons de numéros positifs de reçus interrompent la fusion au lieu de renuméroter les reçus.
- Les anciennes données de paiement sans identifiant sont différenciées par numéro de reçu ou, à défaut, par contenu stable.

## Risques résiduels observés

### 1. Élèves et notes : remplacement silencieux en cas de même clé

La fusion des élèves et des notes utilise une fusion par clé où l'enregistrement présent le plus tard remplace l'autre. Pour les notes, la clé repose sur l'élève, l'année scolaire (ou « legacy »), la période et la matière normalisée en minuscules.

Conséquence : deux sauvegardes qui contiennent des valeurs différentes pour la même identité d'élève ou de note peuvent remplacer silencieusement une version par l'autre. Le comportement peut être utile pour importer une mise à jour volontaire, mais le parcours ne distingue pas une mise à jour intentionnelle d'une divergence entre appareils.

**Recommandation :** ne pas modifier cette règle sans définir un mécanisme métier de résolution (date/version fiable, comparaison de base commune ou écran de conflit). Un refus global immédiat risquerait aussi de bloquer des restaurations légitimes.

### 2. Présences : fusion partielle avec priorité à la sauvegarde importée

Les présences et présences par matière sont fusionnées par date/clé avec une fusion superficielle des entrées. Si le même élève et la même date ont des valeurs divergentes, la valeur importée remplace la valeur locale.

**Recommandation :** conserver les deux versions ou signaler les divergences avant écriture. Ne pas choisir automatiquement une valeur sans règle métier explicite.

### 3. Incidents et événements : remplacement par identifiant

Les incidents et événements sont fusionnés par identifiant, avec priorité à l'enregistrement importé. Il faut vérifier que tous les anciens enregistrements disposent d'un identifiant stable et unique. Des identifiants absents ou répétés peuvent entraîner une fusion incorrecte.

**Recommandation :** valider la présence et l'unicité des identifiants avant fusion, après inventaire de la compatibilité avec les données historiques. Ne pas rejeter les anciennes sauvegardes avant d'avoir mesuré leur format réel.

### 4. Profil de l'établissement : validation structurelle incomplète

Le profil de l'établissement est validé comme objet, mais ses champs internes ne font pas tous l'objet d'une validation dédiée. Les modèles de documents et certains paramètres personnalisés peuvent donc être acceptés sans validation complète de leur structure.

**Recommandation :** établir un schéma versionné pour les champs réellement utilisés, avec compatibilité explicite pour les anciennes sauvegardes. Les données inconnues doivent être conservées si elles ne présentent pas de risque, plutôt que supprimées lors d'une restauration.

### 5. Remplacement complet

Lorsque l'utilisateur désactive la fusion, l'application demande confirmation puis remplace les données locales par la sauvegarde importée. Cette opération est destructive pour les données présentes uniquement sur l'appareil.

**Recommandation :** avant remplacement, proposer une exportation de sécurité locale et afficher clairement l'établissement concerné ainsi que la date de la sauvegarde. Vérifier également que l'identité de l'établissement correspond, lorsque cette information est disponible.

## Décisions de sécurité

- Ne pas changer silencieusement les règles de fusion des élèves, notes ou présences sans tests sur des copies représentatives.
- Ne pas réattribuer les anciennes notes à une année scolaire.
- Ne pas renuméroter les reçus officiels.
- Ne pas fusionner des données appartenant à deux établissements différents.
- Conserver les enregistrements historiques non compris par le nouveau format, sauf preuve qu'ils sont invalides ou dangereux.
- Prévoir une sauvegarde avant toute restauration avec remplacement complet.

## Suite recommandée

1. Ajouter des tests unitaires ciblés pour les divergences élèves/notes, les présences concurrentes et les incidents/événements sans identifiant.
2. Inventorier les formats historiques avant de renforcer la validation des identifiants ou du profil établissement.
3. Concevoir une résolution explicite des conflits de sauvegarde, sans écrasement silencieux.
4. Réaliser la recette sur des copies anonymisées et représentatives, puis sur deux appareils de test.
5. Ne considérer la restauration comme validée qu'après vérification du nombre d'élèves, de notes, de présences, d'incidents, d'événements et de paiements avant/après.

## Statut

Audit documentaire uniquement. Les risques ci-dessus sont des constats sur le comportement du code, pas la preuve qu'une donnée réelle a été perdue. Aucune correction fonctionnelle n'est incluse dans cette branche à ce stade, car les changements de fusion nécessitent des règles métier et des tests de compatibilité supplémentaires.
