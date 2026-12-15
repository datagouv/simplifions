# Adresse du site pour les moteurs de recherche

In production, whatever host serves a page (`production2…`, a server address), the addresses the site gives to search engines start with `https://simplifions.data.gouv.fr`: a page's `<link rel="canonical">` and `og:url`, the URLs of `/sitemap.xml`, and the canonical of a `Page non trouvée` (the requested path and query on that base). Staging, sandbox and development keep the request's host. An article's `og:image` stays on the request's host (an asset).

## Sub-features

- `fiche` — a cas d'usage page served by another host announces the site's address.
- `sitemap` — every `<loc>` of `/sitemap.xml` starts with the site's address.
- `introuvable` — an unknown address keeps its path and query on the site's address.
- `hors-production` — without the site's address set, the canonical keeps the request's host.

## How to get to it (user POV)

- What a search engine reads: the source of any page (`link[rel=canonical]`, `meta[property="og:url"]`) and `/sitemap.xml`.
- Anyone, no login.
- The address is set only when `Rails.env.production?` (`config.x.adresse_du_site` in `config/application.rb`); the drive sets it in its own process, so the server it starts answers like production while the browser reaches it on the container's address.

## Driving it with Capybara

Drive: `features/adresse-du-site.rb` (SKILL.md § Drive).

Preconditions: baseline catalogue (one visible démarche).

- **Fiche.** With the site's address set, open the first visible démarche on the container's address: `canonical` and `og:url` read `https://simplifions.data.gouv.fr/demarches/<slug>`, while the browser's URL starts with the container's address.
- **Sitemap.** `/sitemap.xml`: every `loc` starts with `https://simplifions.data.gouv.fr/`, `/demarches` among them.
- **Introuvable.** `/page-inexistante?source=verif`, error pages shown as in production: H1 `Page non trouvée`, canonical `https://simplifions.data.gouv.fr/page-inexistante?source=verif`.
- **Hors production.** Address unset, the same démarche: canonical starts with the container's address.
- **Proof.** `tmp/verify/adresse-du-site/<browser>-{fiche,sitemap,introuvable,hors-production}.png` and `read-back.txt`: the addresses read on each page.

## Gotchas

- Development shows the detailed error page for an unknown address: the drive turns `action_dispatch.show_detailed_exceptions` off for its run, as production does, then puts it back.
- The address is read on each URL built, so setting `Rails.configuration.x.adresse_du_site` in the drive's process is enough; it is reset at the end.
