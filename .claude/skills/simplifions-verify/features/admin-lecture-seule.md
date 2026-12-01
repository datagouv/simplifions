# Identifiant Grist et champs data.gouv en lecture seule

The administration never offers a row's Grist identifier as a field: changing it made the next Grist import delete the row. A solution's six data.gouv fields show in a `Repris de data.gouv.fr` block, read-only: the data.gouv refresh rewrites them.

## Sub-features

- `lecture-seule-grist` no `grist_id` field on an edit page, démarches included (spec only).
- `lecture-seule-datagouv` a solution's data.gouv fields in the read-only block `Repris de data.gouv.fr`.
- `lecture-seule-requete` a value sent anyway by a crafted request is ignored (spec only).

## How to get to it (user POV)

- `/admin/solutions/<id>/edit` of a solution with a data.gouv UID: the `Repris de data.gouv.fr` list (titre, organisation, logo URL, accès, accès des acteurs publics, badges).

## Driving it with Capybara

Drive: `features/admin-lecture-seule.rb` (SKILL.md § Drive).

Read-only: it opens existing catalogue rows and saves nothing. Preconditions: logged in, catalogue imported (a solution with a `datagouv_titre`).

- **data.gouv.** First solution with a `datagouv_titre`: block `Repris de data.gouv.fr` with `Titre : <datagouv_titre>`, no input named `solution[datagouv_*]`.
- **Proof.** Screenshots and `read-back.txt` in `tmp/verify/admin-lecture-seule/`.

## Gotchas

- A value sent anyway by a crafted request is ignored (strong params); the request specs (`spec/requests/admin/crud_spec.rb`) cover it, the browser cannot send it.
