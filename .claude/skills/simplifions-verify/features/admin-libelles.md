# Libellés en français dans l'administration

The seven admin forms name their fields with the Grist words (`Identifiant data.gouv`, `Mots-clés`, `Type d’intégration`), show list values in French (`Donnée utile (API ou jeu de données)`, `L’utilise`), explain ambiguous fields with a hint inside the label, and follow the order of the Grist record cards, except a solution's form, which opens on `Catégorie de solution`, then on an API the box `A une page solution`, then `Identifiant data.gouv`.

## Sub-features

- `libelles-noms` fields named with the Grist words (`Identifiant data.gouv`, `Mots-clés`, `Type d’intégration`).
- `libelles-valeurs` selects show French values (`Donnée utile (API ou jeu de données)`, `L’utilise`), the key is stored.
- `libelles-aide` an ambiguous field carries its hint inside its label (`Type de recommandation`).
- `libelles-ordre` fields follow the order of the Grist record cards, a solution's `Catégorie de solution` and `Identifiant data.gouv` first, with on an API the box `A une page solution` between them (spec only).

## How to get to it (user POV)

- `/admin/recommandations/<id>/edit`: select `Type de recommandation` with its hint.
- `/admin/solutions/<id>/edit`: `Catégorie de solution : <nom>` as text (button `Changer de catégorie`), then on an API the box `A une page solution`, then field `Identifiant data.gouv`.
- `/admin/integrations/<id>/edit`: `API ou jeu de données`, then `Solution`, then `Type d’intégration`.
- `/admin/demarches/<id>/edit`: `Icône du titre`, `Nom`… (the state is no longer a field: see admin-colonne-actions.md).

## Driving it with Capybara

Drive: `features/admin-libelles.rb` (SKILL.md § Drive).

Read-only: it opens existing catalogue rows and saves nothing. Preconditions: logged in, catalogue imported (a `niveau_1` recommandation, a solution with a data.gouv UID and a category, a `consomme` intégration).

- **Values.** The selects (and the solution's category text) show the stored key's French label: `Type de recommandation` = `Donnée utile (API ou jeu de données)`, `Catégorie de solution : <the name of the « Catégorie de solution » word whose nature is the key>` shown as text (it changes through `Changer de catégorie`, see `admin-formulaire-solution.md`), `Type d’intégration` = `L’utilise`.
- **Order.** The read-back lists each form's labels and legends in page order (own text, hint left out).
- **Proof.** Screenshots and `read-back.txt` in `tmp/verify/admin-libelles/`. Saving a French option stores the key: `features/admin-vocabulaires.rb` opens the form with `Usager` already chosen and reads back `categorie == "usager"`.

## Gotchas

- Labels carry their hint inside: `find_field 'Type de recommandation'` matches by substring, `label.text` includes the hint.
