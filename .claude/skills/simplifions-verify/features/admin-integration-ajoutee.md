# Une intégration ajoutée depuis la fiche d'une solution

On a solution's fiche, the API or solution of a row is chosen in a filterable list with a single choice, like `Démarche gérée par` on a démarche ([admin-liste-filtrable.md](admin-liste-filtrable.md)): the field shows the current choice, a click in it (or ArrowDown) opens every choice in a list laid over the page under it, typing narrows them by a part of the name or of the provider's name (not shown); clicking a choice puts its name in the field and closes the list, leaving the field without choosing brings the current choice back; no counter. Each choice shows its category in a small badge. On the blank row, choosing fills an empty `Statut` with `✅ en production`. Adding in `API et données intégrées` an API that one or more démarches recommend opens a window `Cocher l’intégration dans les démarches`: one box per démarche recommending that API, none checked, first and marked `Solution déjà référencée ici` those where the solution already has a checked intégration; `Ajouter ces intégrations aux démarches sélectionnées` adds the intégration to the checked ones without leaving the fiche, `Plus tard` closes. Every row of `API et données intégrées` whose API a démarche recommends offers a button that reopens the window, even after a reload: `Ajouter aux démarches` when the intégration is checked in no démarche, else `Démarches (<n>)` (titled `Modifier les intégrations aux démarches (<n>)`), its checked démarches checked in the window. The same API (or solution, or jeu de données) can be integrated, or provided, only once by the same solution: a second identical row is refused on the row, its select framed in red with `Déjà dans la liste : …`, and nothing is created.

## Sub-features

- `listes-fermees` arriving on `API/jeu de données fournis` or `API et données intégrées`, no choice list is open, even for an API whose name ends with spaces.
- `fournisseur` typing the provider's name in the row's filter shows its APIs; clicking one checks it.
- `fenetre` the window after the add, its boxes ordered, none checked, the démarches where the solution figures marked.
- `rouvrir` after `Plus tard`, the row's `Ajouter aux démarches` reopens the window.
- `demarches-cochees` `Ajouter ces intégrations aux démarches sélectionnées` saves the checked démarches, still on the fiche.
- `doublon` the same API added again is refused on the row, in error state.

## How to get to it (user POV)

- Admin: `/admin` → `Solutions` → a solution → tab `API et données intégrées` → the blank row → `Ajouter`.
- Admin only.

## Driving it with Capybara

Drive: `features/admin-integration-ajoutee.rb` (SKILL.md § Drive).

Preconditions: logged in. The drive creates, all masked so every save is immediate, a logiciel `Vérif verify-map <browser>`, two APIs `… api` and `… autre api` (data.gouv provider `… fournisseur`), an API `… d'espace  api ` it integrates too, two démarches `… où elle figure` (recommending both APIs, the logiciel's intégration of `autre api` checked in it) and `… autre` (recommending `api`); all deleted at the end. No catalogue row is touched.

- **Lists closed.** The logiciel's fiche (it integrates an API named `… d'espace  api ` with spaces inside and at the end): `API/jeu de données fournis`, then `API et données intégrées`: no choice list shown; the same after a reload of the page.
- **Provider in the choices.** The logiciel's fiche, tab `API et données intégrées`: in the blank row's `API ou jeu de données` filter, the provider's name shows both APIs, in a list laid over the page (the row's `Ajouter` does not move); clicking `<api> (API)` checks its radio `integration[integree_id]`, the field then reads `<api> (API)`, the list is closed and the row's empty `Statut` now reads `✅ en production`.
- **Window.** The logiciel's fiche, tab `API et données intégrées`, `api` in the blank row, `Ajouter`: the window `Cocher l’intégration dans les démarches` opens, its boxes `… où elle figure` with the badge `Solution déjà référencée ici` then `… autre`, both unchecked.
- **Later, then reopen.** `Plus tard`: window closed; the new row offers `Ajouter aux démarches`; clicking it reopens the window, both boxes unchecked.
- **Check and save.** Check `… autre`, `Ajouter ces intégrations aux démarches sélectionnées`: window closed, still on the logiciel's fiche, `enregistré` in the message, base `demarche_ids` is `… autre` alone, and the row now offers `Démarches (1)`, its `Enregistrer` greyed, no choice list open.
- **Duplicate refused.** The same API in the blank row, `Ajouter`: `Déjà dans la liste` on the row, whose select is in error state, no window, still one intégration from the logiciel to the API in base.
- **Proof.** `tmp/verify/admin-integration-ajoutee/`, steps `proposition-avec-le-fournisseur`, `fenetre`, `bouton-de-la-ligne`, `demarches-cochees`, `doublon-refuse`.

## Gotchas

- The window opens with a DSFR transition: wait for `dialog[open]`.
