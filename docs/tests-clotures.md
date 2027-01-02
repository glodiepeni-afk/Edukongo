# Tests des clôtures

## Automatiques
- `npm run build` : tests Node et compilation.
- `tests/sql/run.sh` : PostgreSQL local jetable (ne valide PAS Supabase).

## Manuels, sur un projet Supabase de test uniquement
Appareil A : Directeur. Appareil B : Enseignant. Deux écoles de test.

| # | Action | Attendu |
|---|--------|---------|
| 1 | B saisit une note, période ouverte | acceptée |
| 2 | B passe hors ligne et modifie cette note | gardée sur B |
| 3 | A clôture puis synchronise | clôture enregistrée |
| 4 | B se reconnecte et synchronise | alerte de refus, note officielle inchangée |
| 5 | B ouvre la rubrique Notes | saisie refusée listée |
| 6 | B enregistre une présence | acceptée |
| 7 | A change les frais et le modèle de bulletin | clôture conservée |
| 8 | Couper le réseau pendant l'étape 4, puis recommencer | aucune perte, aucun doublon |
| 9 | Consulter la 2e école | inchangée |
