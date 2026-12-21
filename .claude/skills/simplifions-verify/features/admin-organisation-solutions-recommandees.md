# Refuser, depuis la fiche d'une organisation, de rendre privée une solution recommandée

A solution recommended in a démarche must stay public. On an organisation's fiche, every change that would make such a solution private is refused, the fiche keeping what was typed: choosing `Privé` while the organisation is the only `Public` operator of a recommended solution, unchecking such a solution in the `Solutions` list, checking a recommended solution with no operator on a `Privé` organisation, and deleting the organisation. The summary at the top says what was refused; the field says how to go on.

## Sub-features

- `organisation-type-refuse` `Privé` refused: summary `Public ou privé : cette organisation ne peut pas être privée, car des solutions sont recommandées dans des démarches.`, under `Public ou privé` the message naming each solution and its démarches count (`<solution> (1 démarche)`).
- `organisation-case-decochee` unchecking refused: summary `<solution> ne peut pas être décochée : elle deviendrait privée alors qu’elle est recommandée dans 1 démarche.`, the box under the field `Retirez cette solution des démarches où elle est recommandée, ou bien recochez-la pour continuer.`
- `organisation-case-en-erreur` the refused box stays shown in the `Solutions` list although unchecked, also after the filter is typed then cleared (the list otherwise shows only checked boxes).
- `organisation-case-cochee` checking refused on a `Privé` organisation: summary `<solution> ne peut pas être cochée : …`, the box `… ou bien décochez-la pour continuer.`
- `organisation-suppression-refusee` `Supprimer cette organisation`, confirmed: the fiche stays, summary `« <nom> » ne peut pas être supprimée : ces solutions deviendraient privées alors qu’elles sont recommandées dans des démarches : <solution> (1 démarche).`

## How to get to it (user POV)

- `/admin` → `Référentiels` → `Organisations` → click a name: `/admin/organisations/<id>/edit`, the radios `Public ou privé`, the `Solutions` list, `Enregistrer`, `Supprimer cette organisation`. Admin only.

## Driving it with Capybara

Drive: `features/admin-organisation-solutions-recommandees.rb` (SKILL.md § Drive).

Preconditions: logged in. The drive creates, through Active Record, a `Public` organisation `Vérif verify-map <browser>` operating a brique `Vérif verify-map <browser> a`, a `Privé` organisation `Vérif verify-map <browser> privée`, an API with a page and no operator `Vérif verify-map <browser> b`, and a démarche recommending both solutions; all removed at the end. No catalogue row is touched, and only its own organisation is ever deleted.

- **Type.** The public organisation's fiche, `Privé`, `Enregistrer` → summary `1 erreur à corriger` with the type refusal, the message under `Public ou privé` names `<a> (1 démarche)`, `Privé` still chosen; base still `Public`.
- **Uncheck.** Its fiche again: the `Solutions` list shows only `<a>`, checked; uncheck it, click the H1 (leaving the list), `Enregistrer` → the summary's `décochée` line, the box unchecked, shown, its message `… recochez-la pour continuer.`; base still links `<a>`.
- **Box in error.** Same page: type `zzz` in the `Solutions` filter (no box shown), then `Effacer le filtre des solutions` → the unchecked box in error is shown again, alone.
- **Check.** The `Privé` organisation's fiche: filter `<b>`, check it, `Enregistrer` → the summary's `cochée` line, the box checked, its message `… décochez-la pour continuer.`; base links no solution.
- **Delete.** The public organisation's fiche, accept `Supprimer cette organisation` → the same fiche, the summary's refusal naming `<a> (1 démarche)`; the organisation still in base.
- **Proof.** `Se déconnecter` asks `Quitter sans enregistrer les modifications ?` (a refused fiche counts as modified), accepted; `tmp/verify/admin-organisation-solutions-recommandees/`.

## Gotchas

- A brique with no operator counts as private: unchecking the only public organisation is enough. An API counts as private only with a `Privé` operator, which the `Check` step adds.
- Cleanup removes the démarche first: an organisation operating a recommended solution refuses its own deletion, the drive's included.
- App defect, [SIM-417](https://linear.app/pole-api/issue/SIM-417/bug-enregistrer-ne-reagit-pas-juste-apres-avoir-decoche-une-solution): in Firefox and Chrome, `Enregistrer` clicked right after unchecking a box sends nothing when the page is scrolled far enough that the `État et actions` column moves up with it (about 525 to 700 px at 1280×1024, organisation with two solutions; not at the very bottom, list off-screen). The unchecked box hides on the button's press, the form gets 64 px shorter, the column moves up with it, and the release lands beside the button. The drive leaves the list first so the refusal stays proven; drop that click once the defect is fixed.
