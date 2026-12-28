# Plan du site

The `Plan du site` page lists the site's eight entries, each a level-2 heading link; under `Cas d'usages`, `Solutions` and `Articles`, one link per visible cas d'usage, per visible solution with a page (an API too when it has « A une page solution ») and per article, in alphabetical order; under `À propos`, the two doctrine pages and the `Guide pour la simplification`. A fiche whose description is cut for search engines and link previews keeps its apostrophes readable in `meta description` and `og:description`.

## Sub-features

- `feuilles` — one link per visible cas d'usage, solution with a page and article, alphabetical.
- `a-propos` — doctrine pages and guide under `À propos`.
- `mobile` — no horizontal scroll at 375 px.
- `description-fiche` — a truncated fiche description shows `'`, never `&#39;`.
- `ancienne-adresse` — the doctrine des démarches' former address leads to the new one, anchor kept.

## How to get to it (user POV)

- Footer link `Plan du site` on every page → `/sitemap`.
- The description: source of `/demarches/<slug>` or `/solutions/<slug>` (`meta name=description`, `meta property=og:description`), what a search engine or a shared link shows.
- The doctrine: `/doctrine-referencement-demarches`; links published before the rename say `/doctrine-referencement-cas-usages#referencement-cas-usage`.
- Anyone, no login.

## Driving it with Capybara

Drive: `features/plan-du-site.rb` (SKILL.md § Drive).

Preconditions: baseline catalogue; one visible démarche whose chapo is longer than 155 characters and keeps an apostrophe once cut.

- **Open.** Home, footer `Plan du site` → `/sitemap`.
- **Feuilles.** The links of the list right under `Cas d'usages`, `Solutions`, `Articles` equal `Demarche.visibles.order(:nom)`, `Solution.visibles.avec_page.order(:nom)` (names squished: the browser collapses spaces), the article titles sorted.
- **À propos.** Its list reads the two doctrine pages then `Guide pour la simplification`.
- **Mobile.** 375 wide: `scrollWidth` not above `innerWidth`.
- **Description.** That démarche's page: `meta description` content contains `'` and no `&#39;`, `og:description` the same.
- **Ancienne adresse.** Visit `/doctrine-referencement-cas-usages#referencement-cas-usage`: the address becomes `/doctrine-referencement-demarches#referencement-cas-usage`, H1 `Doctrine de référencement des démarches`, the section title in view.
- **Proof.** `tmp/verify/plan-du-site/<browser>-{bureau,mobile,description-fiche,ancienne-adresse}.png` and `read-back.txt`: counts per entry against the base, widths, the description read.

## Gotchas

- `ul a` scoped to an `li` also matches its heading link (the outer list is an ancestor): use `:scope > ul a`.
- Dev names carry trailing or double spaces (`Gestion RH secteur public `, `Loisiciel  (ILE)`): compare squished.
- Firefox does not go below about 500 px wide; the mobile step reads 488/500 there.
