# Explorer le catalogue des cas d'usages

Visitors browse the list of cas d'usages (démarches), narrow it by full-text search and by four facets, and see how many match.

## Sub-features

- `catalogue-liste` shows the visible démarches, 20 per page, with a result count.
- `catalogue-recherche` filters by the `Rechercher` text field.
- `catalogue-facettes` filters by acteur, usager, catégorie de solution, type de simplification: each value is a DSFR selectable tag (a submit button, `aria-pressed`) showing its count, applied on click, disabled when it leads to no result unless chosen; several values of one facet add up (« ou »), facets combine (« et »). The focus then lands on the result count « N résultats sur M » (« sur M » only while a filter leaves some out). Acteurs show Communes et groupements, Départements, Régions, État, the 5 others in a native `details` « Afficher les 5 autres » (open when one of them is chosen, works without JavaScript; so does « Plus de filtres »). The tri keeps its select, applied by `Trier`, a button shown only while the chosen tri differs from the applied one.
- `catalogue-solution-recherchee` the facet `Solution recherchée` keeps three entries on both lists, `API, données, brique logicielle`, `Logiciel métier "clé en main"`, `Site de consultation`, never `API` nor `Jeu de données`; on `/solutions` an entry keeps the solutions whose catégorie is that word's (`API, données, brique logicielle` = briques techniques and the API with « A une page solution »).
- `catalogue-autre-catalogue` the header button `Solutions référencées` opens `/solutions`; when a search or a filter also matches the other catalogue, a box after the third result of the first page (after the last one when there are fewer; inside the « Vous n'avez pas trouvé ce que vous cherchez ? » box when the list is empty) says « Votre recherche correspond aussi à N solutions référencées. » (« … démarches référencées. » on `/solutions`), and its button `Voir les N solutions` (`Voir la solution` for one) opens the other catalogue with the same filters.
- `catalogue-tuile-acteurs` a démarche card and a démarche page say who manages it, « Gérée par les … » (« Gérée par Tous les acteurs publics »), like the facet `Démarches gérées par`, and who it is for, « Démarche à destination des … », like the facet `Démarches à destination des`; on `/solutions` the two facets read `Solutions avec données des` and `Solutions à destination des`, and a solution card and a solution page say « Solution intégrant des données des … » and « Solution à destination des … » (« de Tous les acteurs publics »); a solution that provides data shown on its page and integrates none says « Solution fournissant des données des … », one that shows neither says « Solution pour les … ».
- `catalogue-titre-filtres` the H2 « Filtrer les cas d'usages » / « Filtrer les solutions » is read by screen readers only (`fr-sr-only`): the search bar follows the H1 on screen.

## How to get to it (user POV)

- Header menu `Cas d'usages`, or the home page form `Explorer les démarches référencées`.
- URL `/demarches` (`/solutions` for the other type); `/cas-d-usages` redirects there.
- Filters live in the URL (`?q=…&target-users=entreprises`), so a filtered list is shareable.
- Anyone, no login.

## Driving it with Capybara

Drive: `features/catalogue-cas-usages.rb` (SKILL.md § Drive).

Preconditions:

- Launch done and doctor green (SKILL.md § Launch, § Doctor).
- At least one visible démarche whose title contains « marchés publics » and targets entreprises, and at least one visible solution found by « marchés publics ».

- **Open the list.** `page.visit("/demarches")`. H1 `Cas d'usages`, a `[role=status]` paragraph `N résultats`.
- **Card wording.** `/demarches`: the page shows `Gérée par` and `Démarche à destination des`; the page of a démarche that has acteurs and usagers shows both too; `/solutions` shows the facets `Solutions avec données des :` and `Solutions à destination des :` (no `Démarches gérées par`), and cards with `Solution à destination de` and `Solution intégrant des données des`; the page of a solution with « Données et API fournies » and no « Données et API utilisées » shows `Solution fournissant des données des`. Screenshot `fiche-solution-fournisseuse`. Screenshots `tuile-demarche`, `tuile-solution`.
- **Filter heading.** On `/demarches` then `/solutions`: an H2 `Filtrer les cas d'usages` / `Filtrer les solutions` exists with `visible: :all` and is drawn 1 px wide at most; nothing visible sits between the H1 and the `Rechercher` field (vertical gap under 60 px). Screenshot each.
- **Solution recherchée.** On `/demarches` then `/solutions`, the tags under `Solution recherchée` read `API, données, brique logicielle`, `Logiciel métier "clé en main"`, `Site de consultation`, nothing else; on `/solutions` click `Site de consultation (N)`: focus on the count, which equals N and `Solution.catalogue("categorie-de-solution" => "portail-consultation").count`. Screenshot `solution-recherchee`.
- **Search.** `fill_in "Rechercher", with: "marchés publics"` then `click_button "Rechercher"`. URL gains `q=`, the count drops.
- **Facet.** Under the heading `Démarches à destination des`, click the tag `Entreprises (N)`. URL gains `target-users=entreprises`; the focus is on the count (`resultats`); the count equals the N the tag showed.
- **Proof.** Screenshot, and the page count equals `Demarche.catalogue({ "q" => "marchés publics", "target-users" => "entreprises" }).count`.
- **Several.** Click the tag `Associations (N)`: URL has `target-users=entreprises%2Cassociations`, the count equals `Demarche.catalogue` for both, and is not below the Entreprises count. Screenshot `cumul`.
- **Actor.** Click the tag `Communes et groupements (N)`: URL gains `fournisseurs-de-service=communes`, the count equals the base. Screenshot `acteur`.
- **Show more.** the `details` of `Afficher les 5 autres` is closed; click its `summary`, then the tag `Tous les acteurs publics (N)`: the URL has `communes%2Ctout-acteurs-publics`, the block is still open, the count equals the base. Screenshot `afficher-plus`.
- **Remove.** Click each pressed tag (`aria-pressed=true`) in turn: none left, the count is back to the search count. Screenshot `retrait`.
- **Sort.** No `Trier` button at first. Choose `Date de création` in `Trier par :`: `Trier` shows; back to `Pertinence`: it hides; `Date de création` then `Trier`: URL has `sort=-created`, `Trier` hidden again. Screenshot `tri`.
- **Other catalogue.** `/demarches`, header button `Solutions référencées` → H1 `Solutions`. `/demarches?q=marchés publics`: the text « Votre recherche correspond aussi à N solutions référencées. » with N = `Solution.catalogue("q" => "marchés publics").count`; its button `Voir les N solutions` opens `/solutions?q=…` showing N results. Screenshot `autre-catalogue`.
- **No result.** `/demarches?q=marchés publics`: the tag `Particuliers (0)` is disabled. Search `zzzz` with Enter: the focus lands on « Vous n'avez pas trouvé ce que vous cherchez ? » (`#resultats`). Screenshot `aucun-resultat`.
- **Articles.** The articles filters share the catalogue partials. `/articles`, Enter on `Guide de base (N)` under `Type d'article :`: the focus lands on `#resultats` « N article(s) sur M »; tags with no article are disabled. Screenshot `articles`.
- **Without JavaScript.** JavaScript off, `/demarches?types-de-simplification=dlnuf`: « Plus de filtres » is open and its chosen tag shows; clicking the `summary` `Afficher les 5 autres` shows `Tous les acteurs publics (N)`. Screenshot `sans-js`.

## Gotchas

- Capybara counts an `fr-sr-only` element as visible (1 px, clipped): measure its width instead of `assert_no_selector`.
- Read the count only after `assert_current_path(/q=march/, url: false)`: Chrome returns the old page otherwise.
- Facet values are slugs (`entreprises`), labels are capitalised (`Entreprises`).
- The footer repeats some facet labels as links (`Départements`): click the tag button (its text ends with its count).
- A tag sends the current values of its facet (hidden field) then its own. With JavaScript the form keeps the last value of each parameter and drops the empty ones; without it the URL can hold the facet twice, and the last one counts.
