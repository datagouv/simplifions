# Fournisseurs de services

The admin table `types_acteurs` is named « Fournisseurs de services » (Grist's word). A fournisseur is read before it is edited, and its « Regroupements » (the public `Démarches gérées par` filters) are ticked from the closed list `TypeActeur::FILTRES`.

## Sub-features

- `fournisseurs-lire` the table « Fournisseurs de services »; a row opens on its read page (`Regroupements`…), button `Modifier`.
- `fournisseurs-formulaire` `Regroupements` checkboxes; `Ce que cela inclut` and `Codes juridiques` hinted `Mémo interne, non affiché sur le site`.
- `fournisseurs-enregistrer` create or untick, back on the read page; the list's `Regroupements` column follows.
- `fournisseurs-supprimer` `Supprimer ce type d’acteur` from the edit page.

## How to get to it (user POV)

- Dashboard `/admin` → link `Fournisseurs de services`, or the header `Référentiels` → `Fournisseurs de services`; URL `/admin/types_acteurs` (unchanged).
- List columns `Id`, `Nom` (links to `/admin/types_acteurs/<id>`, the read page), `Regroupements` (filter labels).
- Read page: `dt`/`dd` Regroupements, Ce que cela inclut, Codes juridiques, Démarches, Solutions, Identifiant Grist; button `Modifier`.
- Form: fieldset `Regroupements` of checkboxes; `Ce que cela inclut` and `Codes juridiques` hinted `Mémo interne, non affiché sur le site`. Saving returns to the read page.

## Driving it with Capybara

Drive: `features/admin-fournisseurs-de-services.rb` (SKILL.md § Drive).

Preconditions: logged in, no row named `Vérif verify-map <browser>`.

- **Read a real row.** First fournisseur with slugs, opened from the list: read page URL, `Regroupements` = `regroupements` in base.
- **Edit form.** `Modifier`: checked boxes = its slugs; both memo hints.
- **Create.** `/admin/types_acteurs/new`, name, tick `Régions` and `Tous les acteurs publics`, save: lands on the read page, slugs read back.
- **Untick.** `Modifier`, untick `Régions`, save: base slugs `tout-acteurs-publics`, list column says `Tous les acteurs publics`.
- **Delete.** From the edit page: `« <nom> » supprimé.`, `reste_en_base=0`.
- **Proof.** Screenshots and `read-back.txt` in `tmp/verify/admin-fournisseurs-de-services/`.

## Gotchas

- Never tick or untick on a real row: the slugs drive the public filters.
