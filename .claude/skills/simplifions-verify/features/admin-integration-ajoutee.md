# Une intégration ajoutée depuis la fiche d'une solution

On a solution's fiche, the API or solution of a row is chosen in a filterable list with a single choice ([admin-liste-filtrable.md](admin-liste-filtrable.md)): the field shows the current choice, a click in it (or ArrowDown) opens every choice in a list laid over the page under it, typing narrows them by a part of the name or of the provider's name (not shown); clicking a choice puts its name in the field and closes the list, leaving the field without choosing brings the current choice back; no counter. Each choice shows its category in a small badge. On the blank row, choosing fills an empty `Statut` with `✅ en production`. Adding in `API et données intégrées` an API that a card of one or more démarches counts opens a window `Cocher l’intégration dans les démarches`: one box per démarche with such a card, none checked, first and marked `Solution déjà référencée ici` those where the solution already has a checked intégration; `Ajouter ces intégrations aux démarches sélectionnées` adds the intégration to the checked ones without leaving the fiche, `Plus tard` closes. Every row of `API et données intégrées` whose API a card of a démarche counts (or already checked in a démarche), and every row of `API/jeu de données fournis` whose solution a démarche recommends with no card for the API itself, offers a button that reopens the window, even after a reload (none on a row removed in the draft, or whose API change waits in it): `Ajouter aux démarches` when the intégration is checked in no démarche, else `Démarches (<n>)` (titled `Modifier les intégrations aux démarches (<n>)`), its checked démarches checked in the window. The same API (or solution, or jeu de données) can be integrated, or provided, only once by the same solution: a second identical row is refused on the row, its select framed in red with `Déjà dans la liste : …`, and nothing is created.

## Sub-features

- `donnee-utile` on a provided API, the window checks the démarches where the API is a donnée utile under the card of the solution providing it; saving adds or removes it in each démarche's draft, the message naming them.
- `listes-fermees` arriving on `API/jeu de données fournis` or `API et données intégrées`, no choice list is open, even for an API whose name ends with spaces.
- `fournisseur` typing the provider's name in the row's filter shows its APIs; clicking one checks it.
- `fenetre` the window after the add, its boxes ordered, none checked, the démarches where the solution figures marked.
- `rouvrir` after `Plus tard`, the row's `Ajouter aux démarches` reopens the window.
- `demarches-cochees` `Ajouter ces intégrations aux démarches sélectionnées` saves the checked démarches, still on the fiche.
- `retrait-fournie` removing a provided API from a published fiche announces on its row the démarches whose donnée utile it will leave at publication, with `Annuler`; publishing removes it and says so.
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
- **Provided API useful.** A public brique `… brique` provides `… api`, its card recommended in `… pour la brique`. The brique's fiche, tab `API/jeu de données fournis`, the row's `Ajouter aux démarches`: the window `Cocher les démarches pour lesquelles ces API et jeux de données sont fournis`, with the notice `… attend « Publier le brouillon » sur la démarche.`; the description `Cochez les démarches où « … api » doit apparaître comme donnée utile sous la carte « … brique ».`; check `… pour la brique`, `Enregistrer les données utiles`: `État et actions`, under the `Publiée` / `Masquée` badge, reads `Données utiles au brouillon de : … pour la brique — à publier depuis chaque démarche.`; base: the API is a donnée utile (`niveau_1`) of `… pour la brique`, added to its draft.
- **Provided API removed.** The brique is published (in base). Its fiche, tab `API/jeu de données fournis`, the row's `Supprimer …` (confirm): the struck row reads `Quand cette fiche sera publiée, cette API sera retirée des données utiles de : … pour la brique.` with `Annuler` in place of `Remettre` (accessible name `Annuler le retrait de l’intégration …`); the donnée utile is still in base. `Annuler`: the row is no longer struck, no announcement. A row whose API changes in the draft shows the same announcement naming the old API, with `Annuler` (spec). `Supprimer …` again, then `Publier le brouillon`: `État et actions`, under the `Publiée` badge, reads in small green `Démarches modifiées et publiées : … pour la brique — « … api » retirée de leurs données utiles.`; the donnée utile is gone from base, and the two other provided APIs (`… api bis`, `… api ter`) still show their name in their row's field (after the publish, Turbo used to leave them empty: the rows' radios share one name). A démarche where another card still provides the API keeps it (spec). On a masked fiche the removal is immediate and only the second message shows.
- **Proof.** `tmp/verify/admin-integration-ajoutee/`, steps `proposition-avec-le-fournisseur`, `fenetre`, `bouton-de-la-ligne`, `demarches-cochees`, `doublon-refuse`, `retrait-annonce`, `retrait-publie`.

## Gotchas

- The window opens with a DSFR transition: wait for `dialog[open]`.
