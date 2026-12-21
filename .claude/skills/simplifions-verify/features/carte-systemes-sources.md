# Carte d'une solution qui fournit des systèmes d'information sources

On a démarche page, a recommendation whose useful data are systèmes d'information sources (COMEDEC on `actes-detat-civil`) speaks of them, never of endpoints: `Par cette solution directement`, `Systèmes d’information sources utiles pour ce cas d’usage :`, field `Filtrer les systèmes d’information sources`, whose status region announces `N système(s) d’information source(s)`. Under each integrating solution the counter says `données « <solution> »`, and on a démarche that counts a système source the total says `données au total pour ce cas d’usage`. A card of APIs keeps its words.

## Sub-features

- `carte-sources-mots` volet, table title, filter label of a sources card.
- `carte-sources-annonce` the filter announces systèmes d’information sources.
- `carte-sources-compteurs` tile counter in `données`, total in `données`.

## How to get to it (user POV)

- `/demarches/<slug>` of a démarche whose recommended solution provides systèmes d'information sources (`actes-detat-civil` in the Grist catalogue). Anyone, no login.

## Driving it with Capybara

Drive: `features/carte-systemes-sources.rb` (SKILL.md § Drive).

Preconditions: catalogue imported; a visible démarche with a published level-2 recommendation « Récupérer des données » (a « Partager des données » card sits in another tab and has no integrating solutions) whose useful data are all systèmes d'information sources, with at least one integrating solution (the drive finds it in the database). The Grist import brings no such recommandation: systèmes sources are entered in the admin. On a fresh database (a worktree's) the drive stops on `Mots` with `aucune recommandation à systèmes sources en base`, and the feature is unreachable there.

- **Mots.** Open the démarche, unfold `Par cette solution directement` on that card: title `Systèmes d’information sources utiles pour ce cas d’usage :`, field `Filtrer les systèmes d’information sources`, no `endpoint` in the card.
- **Annonce.** `set('zzzz')` in that field: its `[role=status]` reads `0 système d’information source`.
- **Compteurs.** A tile under that card reads `données « <solution> »` (or `Donnée intégrée` when the card has one datum) and `données au total pour ce cas d’usage`.
- **Proof.** `tmp/verify/carte-systemes-sources/`.

## Gotchas

- The status region is `fr-sr-only`: read it with `visible: :all` and `text(:all)`.
- The card is found by its H3 `Via « <solution> »`; an accordion may be folded on arrival.
