# Éditer une table du catalogue (vocabulaires)

Admins add, edit and delete rows of every catalogue table from plain DSFR forms; vocabulaires is the smallest table and the drive for all seven.

## Sub-features

- `admin-liste` one section per catégorie (`Usager (n)`, `Type de simplification (n)`, `Catégorie de solution (n)`, `Type de solution (n)`), each with a help sentence and a table `Nom` (links to the read page `/admin/vocabulaires/<id>`), `Utilisé par` (`2 démarches · 1 solution`, `Aucune utilisation`), and a `Modifier` link; a button `Ajouter un usager` / `Ajouter un type de simplification` / `Ajouter un type de solution` opens the form with that catégorie chosen; `Catégorie de solution` has none. No pagination, no `Supprimer`; the search filters every section (`admin-listes.md`).
- `admin-lire` read page: H1 = the name, `dt`/`dd` Slug, Catégorie, Démarches, Solutions (for a « Catégorie de solution » word with a nature: the solutions of that catégorie, spec only); button `Modifier`.
- `admin-ranger` in `Usager`, `Type de simplification` and `Type de solution`, each row has a drag handle (none while searching); a drop saves at once and announces `« <nom> » déplacé en position N.`. Without a mouse: the word's edit page has a `Position` field (1 = first of its catégorie), absent for `Catégorie de solution`, whose order is fixed and which has no handle. The order is the one of the admin checkboxes, the site's filters and menus, and the types under a solution's name.
- `admin-creer` form `Nom`, `Slug`, `Catégorie`, checkboxes for linked démarches and solutions (no démarche checkboxes on `API` and `Jeu de données`, spec only).
- `admin-modifier` same form on `/admin/vocabulaires/<id>/edit`, H1 = the row's name, breadcrumb `Administration › Vocabulaires › <nom>`, tab title `<nom> — Modifier — Vocabulaire | Simplifions.data.gouv.fr`; a save leads to the read page, its tab title prefixed with the notice (`« <nom> » enregistré. — <nom> — Vocabulaire | …`) so a screen reader announces it.
- `admin-enregistrer` create and update stay on the row's edit page with `« <nom> » enregistré.` (every table, name or `libelle` for recommandations and intégrations; a published fiche with a draft says `« <nom> » : brouillon enregistré, non publié.`); vocabulaires and fournisseurs de services land on their read page instead.
- `admin-categorie-gardee` a « Catégorie de solution » word (one with a nature) is not deleted: the edit page comes back with `« <nom> » est une catégorie de solution : il se renomme mais ne se supprime pas.`; its edit page has no solution checkboxes, the catégorie is chosen on the solution; it cannot leave the catégorie `Catégorie de solution` (spec only).
- `admin-type-api-garde` the `Type de solution` word of slug `api` marks the API solutions (recommendations, statistics): it is renamed but not deleted, and keeps its slug `api` and its catégorie.
- `admin-supprimer` on the edit page, in the `État et actions` column: confirm dialog `Supprimer « <nom> » ?` followed by what goes or is detached with it (`2 démarches en seront détachées.`), then `« <nom> » supprimé.`

## How to get to it (user POV)

- Dashboard `/admin` → link `Vocabulaires` (also Démarches, Solutions, Organisations, Fournisseurs de services); or the header menu `Référentiels`.
- URL `/admin/vocabulaires`, `/admin/vocabulaires/new`.
- Admin only.

## Driving it with Capybara

Drive: `features/admin-vocabulaires.rb` (SKILL.md § Drive).

Preconditions:

- Logged in (`Verify.login`).
- No row named `Vérif verify-map <browser>` exists.

- **Reach the table.** `click_link "Vocabulaires"`. H1 `Vocabulaires`.
- **Add.** `click_link "Ajouter un usager"`, `Catégorie` already `Usager`, `fill_in "Nom"`, `fill_in "Slug"`, `click_button "Enregistrer"`. Alert `« <nom> » enregistré.`, URL `/admin/vocabulaires/<id>` (read page: Slug, then `Catégorie` `Usager`), H1 `<nom>`, breadcrumb `Administration › Vocabulaires › <nom>` (items read with `visible: :all`, the list sits in a collapsed `fr-collapse` on narrow screens).
- **Read back.** `Vocabulaire.find_by!(nom:)` returns the row with `categorie == "usager"`.
- **Rename.** `click_link "Modifier"`, `fill_in "Nom"` with `<nom> modifié`, save: `« <nom> modifié » enregistré.`, back on the read page, H1 follows. Rename back the same way.
- **Rank.** Without a mouse: `Modifier <nom>` from the list (the new word is last among `Usager`), `fill_in "Position"` with N-1, `Enregistrer`: database and list order swapped, no `Monter`/`Descendre` button on the list. Then drag its handle onto the first usager's (`Verify.glisser`): `déplacé en position 1.`, first in the database and before the other usagers in the home page `target-users` select (after its « all » option). The `Catégorie de solution` section has no handle. Deleting the word afterwards leaves the other usagers in their order.
- **Delete.** `Vocabulaires` from the header menu, under `Référentiels` (`Verify.rubrique`). No `Supprimer` button on the list. `ouvrir_depuis_la_liste` (search `<nom>`, click the name), `click_link "Modifier"`, then `accept_confirm("Supprimer « <nom> » ?") { click_button "Supprimer" }`. Alert `« <nom> » supprimé.`, row gone, `Vocabulaire.where(nom:).count == 0`.
- **Category kept.** Edit page of the word whose nature is `api`, `accept_confirm` then `Supprimer` → error alert `… est une catégorie de solution …`, the row still in the database.
- **API type kept.** Edit page of the `Type de solution` word whose slug is `api`: `Supprimer` → error alert `… repère les solutions de type API …`; `Slug` set to another value, `Enregistrer` → error `reste « api »`, the slug unchanged in the database.
- **Proof.** Screenshots after creation and deletion, both read-backs.

## Gotchas

- The delete goes through a Turbo confirm: `accept_confirm` works in both browsers.
- Deleting a solution or a démarche cascades to its recommendations: never drive delete on those tables with real rows.
