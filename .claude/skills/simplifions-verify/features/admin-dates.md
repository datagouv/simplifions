# Dates de création et de modification tenues seules

The administration dates a démarche or a solution by itself: `cree_le` and `modifie_le` at creation, `modifie_le` at every save of a hidden fiche, at `Publier le brouillon` or `Masquer` on a published one; a recommandation has only `modifie_le`. The forms no longer offer the two fields. The Grist import and the data.gouv refresh keep the Grist dates (they do not go through the admin controllers).

## Sub-features

- `dates-creation` no date field in the form; creating a démarche dates `cree_le` and `modifie_le`.
- `dates-modification` each save of a hidden fiche moves `modifie_le` and keeps `cree_le`.
- `dates-solutions-recommandations` the same on solutions; a recommandation only gets `modifie_le` (spec only).
- `dates-import` the Grist import keeps the Grist dates (spec only).

## How to get to it (user POV)

- `/admin/demarches/new`, `/admin/solutions/new`, `/admin/recommandations/new` and their `edit`: no `Cree le` / `Modifie le` field.
- The dates show on the public pages (`Modifié le`) and in `sitemap.xml` (`lastmod`).

## Driving it with Capybara

Drive: `features/admin-dates.rb` (SKILL.md § Drive).

Preconditions: logged in. The drive creates its own démarche `Vérif verify-map <browser>` (not visible) and deletes it.

- **Create.** `/admin/demarches/new`: no input named `demarche[cree_le]` or `demarche[modifie_le]`. Fill `Nom`, save: `« <nom> » enregistré.` and the page stays on the démarche's edit form, read back `cree_le` within the last minute and `modifie_le` set.
- **Edit.** Rename to `<nom> modifiée` in `Nom`, the column's `Enregistrer`: `modifie_le` later than the creation, `cree_le` unchanged.
- **Delete.** From the edit page, `Supprimer cette démarche`, `« <nom> modifiée » supprimé.`, read back 0 rows.
- **Proof.** Screenshots and `read-back.txt` in `tmp/verify/admin-dates/`.

## Gotchas

- Read back the created row inside `ActiveRecord::Base.uncached` (runner query cache).
- Solutions and recommandations follow the same code path; the request specs (`spec/requests/admin/crud_spec.rb`) cover all three.
