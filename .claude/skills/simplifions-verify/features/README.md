# Features

Index for `simplifions-verify`. One file per user-facing feature; each holds the entry points and what proves it, and its drive `<feature>.rb` sits beside it (the three throwaway-database features are driven by the commands their file spells out).

## Baseline preconditions

- Browsers up and doctor green (SKILL.md § Launch, § Doctor); each drive starts its own server inside its container.
- Catalogue present: at least one visible démarche and one visible solution in `simplifions_development`.
- Admin drives: the dev-only admin exists (`Verify.ensure_admin`), removed at cleanup.
- Data reset: none needed for public features; admin drives delete what they create.

## Driving conventions

- Capybara through `harness.rb`: `Verify.drive` opens the session, one `Verify.check` per labelled bullet; a change is proven in Firefox, in Chrome too for JavaScript or CSS; `/simplifions-verify`'s maintain procedure runs the whole map in Firefox, then in Chrome the drives whose feature touches JavaScript or CSS (SKILL.md § Drive).
- Accessible names and route paths only; `[role=status]` for the result count, `aria-expanded` for accordions.
- Catalogue filters are tag buttons, applied on click (text `Libellé (N)`); the tri select waits for `Trier`; wait on the URL (`assert_current_path(/q=…/, url: false)`) before reading a count.

## Proof rules

- A drive's result lines are the proof: `PASS <check>` or `FAIL <check>: <what it saw>`, then the evidence path.
- Evidence = screenshot + `read-back.txt` line with the page state and the database state, in `tmp/verify/<feature>/`.
- A count on the page is compared with the same query in Active Record.
- A mutation is read back after creation and after deletion.

## Features

- [catalogue-cas-usages.md](catalogue-cas-usages.md) — search and filter the cas d'usages list; the count matches the database.
- [catalogue-ordre.md](catalogue-ordre.md) — the team ranks démarches and solutions with `Rang` in the admin; both catalogues show ranked fiches first, then the others by name, a search keeps that order, `Ordre alphabétique` ignores ranks.
- [fiche-cas-usage.md](fiche-cas-usage.md) — open a cas d'usage from the list and unfold a recommended data source; a moyen d'accès with no solution stays a readable, non-clickable line.
- [carte-systemes-sources.md](carte-systemes-sources.md) — a recommendation whose useful data are systèmes d'information sources speaks of them, not of endpoints; its counters and the démarche total say « données ».
- [matomo-evenements.md](matomo-evenements.md) — the events sent for each visitor gesture, read from the requests the browser sent; a logged-in admin is not measured.
- [fiche-solution.md](fiche-solution.md) — open a solution: operator badge, one tab per category of integrating solution with its count.
- [avis-page.md](avis-page.md) — say whether an article or a fiche was useful: one Matomo event per vote, a thank-you, and after Non or Moyennement a link to write what is missing.
- [article-cartes.md](article-cartes.md) — the solution and cas d'usage cards cited in an article come from the base; a hidden record's card is skipped, the article still renders.
- [connexion-admin.md](connexion-admin.md) — log in as admin, reach the dashboard, log out.
- [admin-vocabulaires.md](admin-vocabulaires.md) — add a vocabulaire row in the administration, then delete it.
- [admin-fiche-demarche.md](admin-fiche-demarche.md) — a saved démarche is edited in place beside its `État et actions` column (save, refused field), intégrations chosen from a card's modal.
- [admin-supprimer-demarche.md](admin-supprimer-demarche.md) — delete from the edit page: the confirmation names the row and what goes with it (démarche drive created, organisation cancelled).
- [admin-organisation-solutions-recommandees.md](admin-organisation-solutions-recommandees.md) — an organisation's fiche refuses `Privé`, an unchecked or checked box and its own deletion when a recommended solution would become private; the refused box stays shown in the `Solutions` list.
- [admin-saisies-controlees.md](admin-saisies-controlees.md) — the four admin fields that broke the public site: URL completed, statut and public/privé closed, slug format refused, empty slug tiré du nom.
- [import-grist.md](import-grist.md) — import the catalogue from Grist into a throwaway database; every solution image attached, data.gouv chained.
- [contenu-html-grist.md](contenu-html-grist.md) — the HTML typed in Grist markdown fields (DSFR callout, `<hr>`) shows on the public pages, never `raw HTML omitted`.
- [rafraichissement-nuit.md](rafraichissement-nuit.md) — run the nightly data.gouv refresh job on a throwaway database, a démarche created in the admin kept, and see the 00:30 UTC recurring task registered in production only.
- [infolettre.md](infolettre.md) — subscribe to the newsletter from the block above the footer: keyboard, malformed address, Brevo unreachable, trap field, sending limit, confirmation page; absent from the admin.
- [rafraichissement-admin.md](rafraichissement-admin.md) — click the admin button that refreshes the catalogue on a throwaway database; the button stays disabled during the run, the dashboard ends on `terminé`.
- [admin-dates.md](admin-dates.md) — create then edit a démarche in the administration: `cree_le` and `modifie_le` set by themselves, no date field in the form.
- [admin-lecture-seule.md](admin-lecture-seule.md) — the Grist identifier is never a field in the administration; a solution's data.gouv fields show as text.
- [admin-identifiant-datagouv.md](admin-identifiant-datagouv.md) — an API saved with a data.gouv identifier shows its data.gouv.fr information at once, says so when nothing came back, and an identifier already used is refused.
- [admin-formulaire-modifie.md](admin-formulaire-modifie.md) — leaving a changed admin form (breadcrumb, link, back) asks first; saving does not; a 422 form counts as changed.
- [admin-libelles.md](admin-libelles.md) — admin forms in the Grist words: French labels and list values, hints inside labels, fields in the Grist record-card order (a solution opens on its catégorie and data.gouv identifier).
- [onglet-solutions-integratrices.md](onglet-solutions-integratrices.md) — the second tab of a cas d'usage groups by category the solutions that integrated its data; same card and window, counter at the cas d'usage total; without JavaScript both tabs read one after the other.
- [tableau-solutions-integratrices.md](tableau-solutions-integratrices.md) — the same solutions as a comparison table per category, shown first on a desktop when it compares more than one datum and one solution, columns grouped by bouquet; « Trier par » orders cards and tables alike; scrolls sideways on mobile with name and counter fixed.
- [donnees-par-un-autre-chemin.md](donnees-par-un-autre-chemin.md) — a datum obtained through an API redistributing the same source, the source itself or a brique checked for the démarche counts; card, window and table say « via … »; an API declares its `Sources redistribuées` in the admin.
- [affichage-personnalise.md](affichage-personnalise.md) — three tags under the breadcrumb of a cas d'usage unfold the sections of their type of solution and fold the others in both tabs; on desktop and tablet the breadcrumb sticks and a button brings the tags back after scrolling.
- [lire-plus.md](lire-plus.md) — Contexte and Cadre juridique folded past 8 lines behind « Lire plus » / « Lire moins »; whole without JavaScript.
- [fiche-donnees-integrees.md](fiche-donnees-integrees.md) — from a cas d'usage card, open the window of the data integrated by its solution: same counts as the card, total = checked rows over rows; a row click shows then hides its detail; Escape gives focus back.
- [admin-erreurs-formulaire.md](admin-erreurs-formulaire.md) — a refused admin form: titled summary with focus and links to the fields, DSFR error under each field, French messages, required fields marked.
- [admin-previsualisation.md](admin-previsualisation.md) — preview a démarche or solution draft as its public page, under a « Prévisualisation » notice; the public page stays as published.
- [admin-listes.md](admin-listes.md) — admin lists: search (and its no-result sentence), 50 rows per page on the tables that have pages, name links to the edit page; démarches and solutions on a grey page, the list on the left of the white fiche, filters folded behind `Filtres`, the last fiches opened under `Vues récemment`.
- [admin-liste-filtrable.md](admin-liste-filtrable.md) — a list of 10 linked rows or fewer shows every box; longer lists show only checked boxes and filter as you type; vocabulaires grouped by category.
- [admin-recommandations-demarche.md](admin-recommandations-demarche.md) — a démarche's recommandations in the blocks of its `Fiche`; a recommandation keeps its own page and its démarche in view.
- [admin-recommandations-en-ligne.md](admin-recommandations-en-ligne.md) — a démarche's solutions recommandées as cards, each with its données utiles and intégrations, edited in windows, cards reordered by drag, drafts kept off the public page.
- [admin-recommandations-avec-la-demarche.md](admin-recommandations-avec-la-demarche.md) — a recommandation added to a démarche, hidden or published, goes online with its `Publier` (`Publier le brouillon` on a published one), shows in its preview, and goes with its `Abandonner le brouillon`.
- [admin-integration-ajoutee.md](admin-integration-ajoutee.md) — adding on a solution's fiche an API that cards of démarches count opens a window to add the intégration to the démarches checked there, those where the solution already figures first and marked `Solution déjà référencée ici`; the same row twice is refused, in error state.
- [admin-integrations-en-ligne.md](admin-integrations-en-ligne.md) — edit, add, delete and see errors on a solution's integrations row by row, in the three tabs `API/jeu de données fournis`, `API et données intégrées` and `Solutions qui l’intègrent`; with a published solution a change waits in a draft (barred `Retirée · à publier` with `Remettre`, `Ajoutée au brouillon`, published or abandoned with the solution), with both masked it is immediate; a bouquet's last tab also lists, read-only, the intégrations of its APIs.
- [ordre-api-fournies.md](ordre-api-fournies.md) — the team ranks a solution's « Données et API fournies » by moving rows (handle, dragged or moved with the arrow keys) in the admin tab `API/jeu de données fournis`; the public order follows, unranked ones by card title.
- [admin-formulaire-solution.md](admin-formulaire-solution.md) — a solution form shows only the fields of its catégorie, its image (removable) and whether it is private; an API gets its page with « A une page solution »; a brique that becomes an API keeps its page.
- [admin-fournisseurs-de-services.md](admin-fournisseurs-de-services.md) — fournisseurs de services (types d'acteurs): read page first, regroupements ticked from the public filters, memo hints.
- [admin-homonymes.md](admin-homonymes.md) — two solutions with the same name show as `<nom> (<catégorie>)` in every admin select, checkbox list and list column.
- [admin-pages-liees.md](admin-pages-liees.md) — admin text areas as tall as their content, `Voir la page publique`, `Voir la fiche` and `?` links to the linked rows, opened in a new tab.
- [admin-saisie-solution.md](admin-saisie-solution.md) — a solution's types as checkboxes on the `Type de solution` words, one-line légende, image removal announced, linked démarches and intégrations shown with links, type changes in its history.
- [admin-colonne-actions.md](admin-colonne-actions.md) — the sticky `État et actions` column of admin forms: save from anywhere, publish or hide, Enter keeps the state, mobile layout.
- [admin-historique.md](admin-historique.md) — a fiche's history page, linked from its column: author (admin, Import Grist, data.gouv), each changed field before → after, ticked words by catégorie.
- [admin-pleine-largeur.md](admin-pleine-largeur.md) — after login, admin pages, header and footer as wide as the window from 1248 px, the previewed page and the public site at the public width, the fiche's side panel still sticky.
- [admin-navigation.md](admin-navigation.md) — under `/admin` the header bar has four entries (À reprendre, Démarches, Solutions, Référentiels and its sub-menu), the current one marked; the public bar elsewhere.
- [admin-integrations-de-l-api.md](admin-integrations-de-l-api.md) — an intégration only offers the démarches where its API counts in the score, and the reverse; an out-of-rule link is marked, refused by the server, dropped by the import.
- [admin-brouillon.md](admin-brouillon.md) — on a published démarche or solution, Enregistrer keeps a draft off the public site; Publier le brouillon puts it online, Abandonner le brouillon drops it.
- [admin-brouillons-en-cours.md](admin-brouillons-en-cours.md) — the démarches and solutions lists mark their drafts `Brouillon` and filter them with `État` `En brouillon`.
- [admin-accueil.md](admin-accueil.md) — `/admin` says `Bonjour`, lists the drafts to resume with what changed, the last modified fiches, the catalogue counts and the `Rafraîchir depuis data.gouv` button.
- [admin-image-refusee.md](admin-image-refusee.md) — a solution image whose content is not png, jpg or webp is refused, on a hidden and on a published solution, with no file or draft kept.
- [admin-onglets.md](admin-onglets.md) — solution edit page in tabs inside one form (a démarche has two); a save reopens its tab, an error opens `Fiche`.
- [contact.md](contact.md) — reach /contact/<besoin> from a cas d'usage page: the page is preselected and cited in the subject and the e-mail, another démarche chosen without reload, copy works, the answer-only steps give no address.
- [matomo.md](matomo.md) — one Matomo hit per page shown, Turbo visits included; a new catalogue search is measured as a search (keyword, catalogue, result count) instead of a page view; every click to another site or on a file link is measured, on every page.
- [depot-direct-ferme.md](depot-direct-ferme.md) — nobody, visitor or admin, can create a file through Active Storage's direct upload address; admin images go through the solution form.
- [title-seo.md](title-seo.md) — a démarche or solution's « Title SEO » typed in the admin becomes its whole tab title and og:title, without the site name; the H1 stays; empty gives the usual title; no field on an API.
- [guides-mis-en-avant.md](guides-mis-en-avant.md) — the home section of three guides, the commune guide card after the third result of the catalogue filtered on communes, and an article's og:image and schema.org `Article` dates.
- [plan-du-site.md](plan-du-site.md) — the footer's Plan du site lists every visible cas d'usage, solution and article under its entry, alphabetical; a truncated fiche description keeps its apostrophes in meta and og tags.
- [adresse-du-site.md](adresse-du-site.md) — in production, the canonical, og:url and sitemap.xml announce https://simplifions.data.gouv.fr whatever host serves the page, a 404 included; elsewhere the request's host.
- [pied-de-page.md](pied-de-page.md) — on every page and in the admin, the footer's five blocks of links open the filtered catalogue, the guides and the comparisons; the presentation links to the home section on what the site brings.
- [clavier-lecteur-ecran.md](clavier-lecteur-ecran.md) — first Tab on « Contenu », catalogue filter tags walked with Tab and applied with Enter, changing numbers announced in status regions (solution counter, endpoints, Sirene demo), icons shown but not read aloud.
- [demo-sirene.md](demo-sirene.md) — the Sirene demo of the article « Qu'est-ce qu'une API ? »: the waiting icon turns, and stays still when the device asks to reduce animations.
- [survol-souris.md](survol-souris.md) — the cas d'usage card and the floating « Proposer une modification » button change colour under a mouse only; on a touch screen they keep their colour.
- [bouton-proposer-modification.md](bouton-proposer-modification.md) — the floating « Proposer une modification » button never hides the element reached with Tab, and is 40 px tall on a phone too.
- [titres-equilibres.md](titres-equilibres.md) — a catalogue card title or a page H1 on two lines breaks into lines of close length; captures at 390 and 1280 px.
- [couleurs-dsfr.md](couleurs-dsfr.md) — card band, counters, « non couvert » icon, grey background of the integrating solutions and the shadows of the home box, article screenshots and floating button take DSFR tokens; before/after captures of each screen at 1280 and 375 px.
