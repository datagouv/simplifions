# Une intégration ne vaut que pour les démarches de son API

Only an intégration typed `L’utilise` has démarches: an API fournie (`La fournit`) or a redistribution has neither `Démarches` group nor `Statut` on its page. The démarches of such an intégration are those where it counts in the solution's score: a card (`niveau_2`, visible or not) on its API or jeu de données, or a card whose données utiles hold it or an API sharing its source (`Sources redistribuées`); or, for an intégration of a brique, those where the brique's own intégrations are checked. A card on a bouquet counts only its données utiles: an intégration of the bouquet itself gets the démarche through the brique path alone, unless the card has no donnée utile (NC Connect), then the card attends its own solution. A démarche that only lists the API as a donnée utile no card counts (waiting for publication, or under no card providing it) is not offered. The intégration form only offers those démarches; the démarche form only offers those intégrations, each one under the card whose API shares its source ([donnees-par-un-autre-chemin.md](donnees-par-un-autre-chemin.md)). A link already out of the rule stays checked, labelled `(hors règle)`, so it can be unchecked. The server refuses an out-of-rule link with `Aucune carte de la démarche « … » ne compte l’API ou le jeu de données intégré` and saves nothing. A new intégration (no API yet) or a démarche recommending nothing shows a hint instead of the list. The Grist import drops such links with a note.

## Sub-features

- `integrations-api-demarche` a démarche's intégrations windows (`Ajouter / modifier une intégration` on each card, `Modifier les intégrations` for those attached to no card) offer only intégrations of APIs one of its cards counts, each one in a single window.
- `integrations-api-integration` an intégration offers only démarches where a card counts its API.
- `integrations-api-score` the `Démarches` window of a solution's row leaves out a démarche where the API counts in no card.
- `integrations-api-hors-regle` an out-of-rule link stays checked, labelled `(hors règle)`.
- `integrations-api-refus` the server refuses an out-of-rule link, names the démarche, saves nothing.
- `integrations-api-aide` a new intégration shows a hint instead of the list.
- `integrations-api-demarche-vide` a démarche recommending nothing shows a hint (spec only).
- `integrations-api-import` the Grist import drops out-of-rule links with a note (spec only).

## How to get to it (user POV)

- `Démarches` → a démarche → a card's `Ajouter / modifier une intégration`; `Solutions` → a solution → tab `API et données intégrées` → a row's `Ajouter aux démarches` or `Démarches (<n>)`; `/admin/integrations` (typed: out of the admin menu) or a solution's row link `Voir la page de l’intégration <libellé>` → `Démarches` group; `/admin/integrations/new`.

## Driving it with Capybara

Drive: `features/admin-integrations-de-l-api.rb` (SKILL.md § Drive).

Preconditions: logged in, catalogue imported. The drive makes its own out-of-rule link: a throwaway démarche `Vérif verify-map <browser>` has a card on the API of the first `L’utilise` intégration of an API, is linked to it, then loses the card. A second one, `Vérif verify-map <browser> sans carte`, lists that API as a donnée utile with no card. Both démarches and the link are deleted at the end. The forged save is refused, so nothing else changes.

- **Démarche 1.** Checkboxes of the intégrations windows, all cards together = `integrations_proposees.count`, fewer than all intégrations; `(hors règle)` labels = checked links outside the rule.
- **Intégration.** The first `L’utilise` intégration, now linked to the throwaway démarche out of the rule: checkboxes = `demarches_proposees.count`, at least one `(hors règle)`.
- **Refus serveur.** A hidden `integration[demarche_ids][]` for a démarche outside the list is injected, `Enregistrer`: error alert naming it, join table unchanged.
- **Fenêtre de la ligne.** The intégration's solution, tab `API et données intégrées`, the intégration's row, `Démarches (<n>)`: the window `Cocher l’intégration dans les démarches` holds `demarches_proposees.count` boxes, `Vérif verify-map <browser>` checked (badge `Solution déjà référencée ici`), no `… sans carte`.
- **Nouvelle intégration.** `/admin/integrations/new`: no démarche checkbox, the hint `Démarches : à cocher une fois l’API ou le jeu de données enregistré…`.
- **Proof.** `tmp/verify/admin-integrations-de-l-api/`.

## Gotchas

- `Intégrations` is in neither the admin menu nor the dashboard: reach its list and its fiches by URL ([admin-navigation.md](admin-navigation.md)).
