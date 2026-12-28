# Une donnée obtenue par un autre chemin

On a cas d'usage page, a solution gets the point of a useful datum it does not integrate itself when it integrates an API that redistributes the same source, the source itself (a « Système d'information source »), or a brique logicielle whose integrations are checked for this démarche. Its card says the path when it integrates none of the card's APIs (« Via la source directement (…) », « Via <brique> » with a link, a long name cut with a DSFR tooltip). A solution integrating an API directly and also through a brique, both checked for the démarche, reads « API « <recommended solution> » et via <brique> » on its card, under the check of the table, and under the row's name in the window. In the window, the row says « via … » under its name while folded; unfolded, the recommended API's details come first, then, on a light grey block, « La solution … récupère … » and the details of the API really used. The comparison table repeats « via … » under the check. The same count reaches the other pages: a logiciel's page lists the démarche under « Cas d'usages simplifiables », with « Comparer avec les autres solutions », even when it gets the data only through a brique or a source; a bouquet's page lists only the solutions integrating one of its APIs directly, each démarche tile giving the cas d'usage page's score. Only integrations checked for the démarche count, and only published briques: a hidden brique is named nowhere on the page and counts for nothing until its fiche is published. In the admin, an API's fiche declares what it redistributes in the tab `Sources redistribuées`; the source's fiche lists `API qui la redistribuent`; a source has no `Publier` button; a redistribution's own page offers neither status nor démarches. A solution's fiche adds APIs, datasets and sources in `API et données intégrées`, briques, logiciels and portals in `Solutions qu’elle intègre`, which also lists, read-only, the solutions providing its APIs (« Via leurs API »).

## Sub-features

- `chemin-tuile-source` a card under a bouquet it does not integrate says « Via la source directement (<SI>) ».
- `chemin-tuile-brique` a card that gets the data through a brique says « Via <brique> », the brique's name a link to its page, cut past 28 characters with a tooltip giving the full name.
- `chemin-double` a solution integrating an API directly and through a brique, both checked for the démarche: its card, its table cell and its row say « API « <recommended solution> » et via <brique> », the brique a link.
- `chemin-ligne-repliee` in the window, a folded row says « via … » under its name.
- `chemin-ligne-depliee` unfolded, the « via » under the name gives way to the sentence « La solution … récupère … » on a light grey block, after the recommended API's details.
- `chemin-tableau` the comparison table writes « via … » under the check.
- `chemin-brique-masquee` a hidden brique is named nowhere on the cas d'usage page; a logiciel that got data only through it leaves the page; another one's card drops « et via ». Published again, the card says « Via <brique> » again.
- `chemin-page-logiciel` a logiciel's page lists the démarche it reaches through a brique, with the link to compare.
- `chemin-donnees-logiciel` a logiciel's page shows, in « Données et API utilisées », after its own APIs, a light grey tile per brique: « Via la brique logicielle « <brique> » », the brique's name a link to its page, its operator badge, its types joined by « · », a folded accordion « <n> API utilisables par « <logiciel> » via « <brique> » » holding the cards of the brique's published APIs, those it also integrates directly included (they are also the first cards of the section), and a link `Voir la fiche` with an arrow.
- `chemin-page-bouquet` a bouquet's page lists a solution integrating one of its APIs with the cas d'usage page's score, not a solution reaching it only through a source.
- `chemin-admin-solutions` a logiciel's brique sits in `Solutions qu’elle intègre`, not in `API et données intégrées`.
- `chemin-admin-redistribution` a redistribution's page offers neither status nor démarches.
- `chemin-admin-sources` an API's tab `Sources redistribuées` adds a source row by row; the source's tab `API qui la redistribuent` lists the API; a source fiche has no `Publier`.

## How to get to it (user POV)

- `/demarches/<slug>`, unfold a « Via … » accordion, read the cards, click the eye; tab `Solutions ayant intégré ces données`, view `Tableau comparatif`.
- `/solutions/<logiciel slug>`, section « Cas d'usages simplifiables »; `/solutions/<bouquet slug>`, section « Solutions intégrant … ».
- Admin: `Solutions` → an API → tab `Sources redistribuées`; a source → tab `API qui la redistribuent`; a logiciel → tab `Solutions qu’elle intègre`; a redistribution row → `Voir la page de l’intégration <libellé>`.

## Driving it with Capybara

Drive: `features/donnees-par-un-autre-chemin.rb` (SKILL.md § Drive).

Preconditions: one public organisation in the catalogue. The drive makes its own rows, all named `Vérif verify-map <browser> …`: a visible démarche recommending a visible bouquet that exposes two APIs (the first with a producer, so its row has a detail), a source redistributed by the first API, a visible portal integrating the source, a visible site integrating the second API and the source, a visible brique with a long name integrating the second API for the démarche and a published API with a data.gouv identifier, a visible logiciel integrating the brique and, directly, the brique's published API, a visible logiciel integrating the second API directly for the démarche and the brique. It deletes them at the end.

- **Source card.** Unfold the portal's accordion under the bouquet card: the portal's card reads `1/2` and `Via la source directement (<source>)`.
- **Brique card.** Unfold the logiciel's accordion: its card reads `Via` then a link to `/solutions/<brique slug>`, its text cut with `…`, its `aria-label` the full name; hovering it shows the DSFR tooltip (`.fr-tooltip--shown`) holding the full name.
- **Double card.** Unfold the second logiciel's accordion: its card reads `API « <bouquet> » et via` and has a link to `/solutions/<brique slug>`.
- **Folded row.** Open the portal's window: the first API's row shows, under its name, `via la source directement (<source>)`, visible.
- **Unfolded row.** Click that row's summary: the « via » under the name is no longer visible; the detail shows `La solution <portal> récupère les informations de cette API, en étant branchée à la source directement (<source>)` on a block whose background is not transparent.
- **Table.** Tab `Solutions ayant intégré ces données`, view `Tableau comparatif`: the portal's cell for the first API shows `via la source directement (<source>)`, visible; the second logiciel's cell shows `API « <bouquet> » et via …`.
- **Logiciel page.** The logiciel's page: « Cas d'usages simplifiables » names the démarche and has the link `Comparer avec les autres solutions`.
- **Logiciel data.** The logiciel's page, « Données et API utilisées »: the first card is the brique's published API; the tile `Via la brique logicielle « <brique> »` has the link `Voir la fiche <brique>` to its page and a folded accordion naming the logiciel; unfolded, it shows the card of the brique's published API.
- **Bouquet page.** The bouquet's page: under « Solutions intégrant … », the site's tile for the démarche reads `2/2`; the portal is not listed.
- **Admin sources.** Logged in, the first API's fiche, tab `Sources redistribuées (1)`: add a second source on the empty row; the tab reads `Sources redistribuées (2)` and the database holds two `redistribue` rows for the API; the source's fiche has the tab `API qui la redistribuent (1)` and no `Publier` button.
- **Admin solutions tab.** Logged in, the logiciel's fiche: tab `API et données intégrées (1)` (its direct API); tab `Solutions qu’elle intègre (1)` holds a row with the brique selected.
- **Redistribution page.** The first API → source redistribution's `Modifier` page: type `Redistribuée` written out, no `Statut` field, no démarche to check.
- **Hidden brique.** Hide the brique, open the démarche page: its name is not in the HTML, the logiciel's card is gone, the second logiciel's card reads `1/2` without « et via ».
- **Published brique.** Publish the brique again: the logiciel's card reads `1/2` and `Via`.
- **Proof.** Read-back of `Recommandation#couvertures` and of the chemins of the portal and the logiciel, `tmp/verify/donnees-par-un-autre-chemin/`.

## Gotchas

- In Firefox, a second load of the démarche page in the same browser session left an unfolded accordion at height 0: the brique checks each close the session and open a new one (`nouvelle_session`), the Firefox container holding one session at a time.
- An accordion unfolds with an animation: read a card's text once it shows what is expected (`assert_text`), or it comes back clipped (« Via »).
- Cards sit in folded accordions and windows after the tabs: find them with `visible: :all` until unfolded or opened.
- The tooltip appears on hover only once the DSFR script has started: wait for the card before hovering.
- The first API is not visible, so its source rows are saved at once, without a draft.
