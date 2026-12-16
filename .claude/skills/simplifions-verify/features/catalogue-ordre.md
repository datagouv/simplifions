# Ordre des catalogues

The team gives a démarche or a solution a `Rang` in the administration. With no sort chosen, `/demarches` and `/solutions` show the ranked fiches first, by rank, then the others by name (accents and capitals ignored); a keyword search keeps that order. The `Trier par :` select offers `Pertinence` (default), `Ordre alphabétique`, `Date de création`, `Dernière mise à jour`.

## Sub-features

- `ordre-rang-admin` the `Rang` field (number, may stay empty) on a démarche fiche and on a solution fiche (shown with the other page fields: hidden for an API without `A une page solution`, a jeu de données, a système source); on a published fiche it waits in the draft like any field; a number it cannot store (`1.5`, `abc`) is refused at `Enregistrer`, `0` or above `9999` at publication, each with an error under the field.
- `ordre-selection` with no sort, ranked fiches first by rank, then the others by name; a keyword search keeps that order.
- `ordre-alphabetique` `Ordre alphabétique` then `Trier`: URL `sort=nom`, cards by name, ranks ignored.

## How to get to it (user POV)

- Admin: `Démarches` or `Solutions` menu, a fiche, field `Rang` under the slug; `Enregistrer` then `Publier le brouillon` on a published fiche.
- Public: `/demarches`, `/solutions`, `Trier par :` above the results; anyone, no login.

## Driving it with Capybara

Drive: `features/catalogue-ordre.rb` (SKILL.md § Drive).

Preconditions:

- Launch done and doctor green (SKILL.md § Launch, § Doctor).
- The drive creates two published démarches and two published solutions named `Vérif ordre …`, ranks one of each, and deletes them at the end.

- **Rank in the admin.** Log in, open the published démarche `Vérif ordre Zèbre <browser>`, fill `Rang` with `1`, `Enregistrer`: the draft is saved, the base still has no rank; `Publier le brouillon`: the base has rank 1. Screenshot `rang-admin`.
- **Team order.** `/demarches`: `Trier par :` shows `Pertinence`; the first card is the ranked démarche, first of `Demarche.catalogue({})` too. Screenshot `selection`.
- **Search keeps it.** Search `Vérif ordre <browser>`: `Vérif ordre Zèbre` (ranked) comes before `Vérif ordre abeille` (unranked, first by name), as `Demarche.catalogue("q" => …)`. Screenshot `recherche`.
- **Alphabetical.** Choose `Ordre alphabétique`, `Trier`: URL has `sort=nom`, `Vérif ordre abeille` comes before `Vérif ordre Zèbre`, as `Demarche.catalogue("q" => …, "sort" => "nom")`. Screenshot `alphabetique`.
- **Solutions.** Rank `Vérif ordre Zèbre <browser>` solution at 1 through its fiche (`Rang`, `Enregistrer`, `Publier le brouillon`); `/solutions`: it is the first card; `/solutions?q=Vérif ordre&sort=nom`: `abeille` first. Screenshot `solutions`.
- **Refused rank.** Back on the démarche fiche, `Rang` `0`, `Enregistrer`, `Publier le brouillon`: an error « … supérieur à 0 » under `Rang`, the base keeps rank 1. Screenshot `rang-refuse`.
- **Proof.** read-back lines: the page titles and the `catalogue` query in the same order, for each step.

## Gotchas

- Ranking a démarche of the shared catalogue would reorder other drives' first cards: the drive ranks only the rows it creates, and deletes them in its `ensure`.
- `Refused rank` runs last: a refused form counts as changed and asks before leaving the page.
- `Rang` is a number field in a `novalidate` form: the browser does not block `0`, the server refuses it.
- The select waits for `Trier`; wait on the URL (`sort=nom`) before reading the cards.
