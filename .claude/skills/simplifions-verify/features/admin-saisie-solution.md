# Saisie guidée d'une solution, éléments liés

A solution's admin form offers its `Type de solution` as checkboxes on the vocabulary words of catégorie `Type de solution` (a word added in `Vocabulaires` shows up there), the `Légende de l’image` as a one-line text field, and the hint `L’image sera retirée à l’enregistrement.` under `Retirer l’image`. Its `API/jeu de données fournis`, `API et données intégrées` and `Solutions qui l’intègrent` tabs list its integrations as editable rows (see [admin-integrations-en-ligne.md](admin-integrations-en-ligne.md)); its `Solutions qu’elle intègre` tab lists the solutions it integrates as editable rows, then, read-only, the solutions that provide an API it integrates (`<solution> — via <API>`, `Voir la fiche`); its `Recommandée dans` tab lists the démarches that recommend it.

## Sub-features

- `saisie-solution-types` `Type de solution` as checkboxes on the `Type de solution` words, including one just added in `Vocabulaires`, saved as ticked, each change shown in the solution's history.
- `saisie-solution-image` `Légende de l’image` on one line, hint `L’image sera retirée à l’enregistrement.` under `Retirer l’image`.
- `saisie-solution-liens` tabs `API et données intégrées`, `Solutions qu’elle intègre`, `Solutions qui l’intègrent` and `Recommandée dans` list the linked rows, and the API lists the solution back.

## How to get to it (user POV)

- `/admin/solutions/<id>/edit`. Admin only.

## Driving it with Capybara

Drive: `features/admin-saisie-solution.rb` (SKILL.md § Drive).

Preconditions: logged in; the drive adds the word `Vérif verify-map <browser> type` (catégorie `Type de solution`) and works on a solution it creates (`Vérif verify-map <browser>`, Brique technique, image + légende, first public organisation so it can be recommended) linked (consomme) to the first visible API that a solution provides (fournie, already published) and that has integratrices and recommended by the first visible démarche; both deleted in `ensure` with their links.

- **Fiche.** Légende is `input[type=text]`; the retirer hint is shown; the `API et données intégrées` and `Recommandée dans` tabs list the API and the démarche; `Solutions qu’elle intègre` lists the solutions that provide that API, as in the database.
- **Other side.** The API's edit page, whose tabs are those of an API (`Solutions qui la fournissent`, `Solutions qui l’intègrent`…, no `API/jeu de données fournis`, `API et données intégrées` nor `Solutions qu’elle intègre`): its `Solutions qui l’intègrent` rows equal its `L’utilise` integrations by intégratrice name (those that provide it are under `Solutions qui la fournissent`) and include the drive's solution.
- **New type.** `Vocabulaires` → `Ajouter un type de solution`, `Nom` `Vérif verify-map <browser> type`, `Slug`, `Catégorie` `Type de solution`, `Enregistrer` → `« … » enregistré.`
- **Types.** The labels under `Type de solution` equal the `Type de solution` words in the order set in `Vocabulaires`, the new word last; tick `Portail agent` and the new word, Tab from `Portail agent` lands on its `?` link (`Fiche de Portail agent (nouvel onglet)`), then on the next box, `Enregistrer` → database has both; untick `Portail agent`, save → database has the new word only.
- **History.** `/admin/historique/solutions/<id>`: the newest version, `Modification par verif@simplifions.local`, has the row `Type de solution | Portail agent, <new word> | <new word>`.
- **Proof.** `tmp/verify/admin-saisie-solution/`, including `etroit-320` and `historique-types`.

## Gotchas

- Read-backs after a mutation go through `ActiveRecord::Base.uncached`.
