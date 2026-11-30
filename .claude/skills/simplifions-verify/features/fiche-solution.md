# Lire une fiche solution

A solution page shows the operator badge (« Solution publique / privée | opérateur ») and, under « Solutions intégrant … », one tab per category of integrating solution with its count. Its example image, when it has one, sits in a black frame with a shadow, its corners square like the frame.

## Sub-features

- `fiche-solution-badge` the operator badge reads « Solution publique | … » or « Solution privée | … ».
- `fiche-solution-onglets` one tab per category of integrating solution with its count, in the model's order; a click switches tab.
- `fiche-solution-carte` integrating solution cards keep the cas d'usage card's blue arrow.
- `fiche-solution-image` the example image sits in a black shadowed frame, its corners square.

## How to get to it (user POV)

- From `/solutions`, click a card title; URL `/solutions/<slug>`, visible solutions only, anyone.

## Driving it with Capybara

Drive: `features/fiche-solution.rb` (SKILL.md § Drive).

Preconditions: a visible solution with integratrices in two categories or more (`bouquet-api-entreprise` in the Grist import), and a visible solution with an image.

- **Open.** Visit the solution with the most tabs (`Solution#integratrices_par_categorie`); the operator badge reads `Solution publique |` or `Solution privée |`.
- **Tabs.** `page.all('[role=tab]').map(&:text)` equals each category's label from `public.onglets_integratrices` with its count, in the model's order.
- **Switch.** Click the last tab; it becomes `aria-selected='true'`.
- **Card arrow.** In the open tab, a card's `.solution-integratrice-card__arrow` is `position: absolute` and its icon blue (`rgb(0, 0, 145)`): the stylesheet is shared with the cas d'usage cards.
- **Example image.** On the first visible solution with an image (by slug), the `.example-image` frame keeps its `4px` black border and its shadow, and its `img` has square corners (`border-radius: 0px`).
- **Proof.** Screenshots after the switch, of the card arrow and of the example image; read-back of the slug, tab texts, model counts and the image's corner, frame and shadow.

## Gotchas

- The operator badge shows only when the solution has an organisation: a solution picked for its tabs but with no organisation fails `Open` on a missing badge, not on its wording.
