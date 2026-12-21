# Onglets de la fiche solution

The edit page of a solution reads in DSFR tabs; their list depends on the solution (an API or a jeu de données gets `Solutions qui la fournissent`, and `Sources redistribuées` or `API qui la redistribuent` may show). A solution with no catégorie, like the drive's, has seven: `Fiche` · `API/jeu de données fournis (<n>)` · `API et données intégrées (<n>)` · `Solutions qu’elle intègre (<n>)` · `Solutions qui l’intègrent (<n>)` · `Recommandée dans (<n>)` · `Historique`. One form wraps the tabs, so switching tabs loses nothing and `Enregistrer`, the draft and the leave warning work as before; the integration tabs `API/jeu de données fournis`, `API et données intégrées` and `Solutions qui l’intègrent` save each line on its own ([admin-integrations-en-ligne.md](admin-integrations-en-ligne.md)), ignored by the column's `Enregistrer` and the leave warning; the `État et actions` column stays on the right. After a save the page reopens on the tab you were on (`?onglet=`); a refused save opens `Fiche`. A démarche reads in two tabs, `Fiche` (its fields) and `Solutions recommandées (<n>)` (the cards, no frame nor heading), inside the same form ([admin-fiche-demarche.md](admin-fiche-demarche.md)); a link of `À la publication` opens the tab holding its target. New démarche and solution pages have no tabs.

## Sub-features

- `onglets-demarche` a démarche's edit page has the tabs `Fiche` and `Solutions recommandées (<n>)`.
- `onglets-solution` the seven tabs; arrow keys move between them and the hidden `onglet` field follows.
- `onglets-enregistrer` one form across tabs: `Enregistrer` keeps changes from every tab and reopens the tab you were on (`?onglet=`).
- `onglets-erreur` a refused save opens `Fiche`.
- `onglets-etroit` `?onglet=historique` opens that tab, no horizontal scroll at 375 px.
- `onglets-nouvelle` a new démarche or solution page has no tabs (spec only).

## How to get to it (user POV)

- `Solutions` → a solution; `Démarches` → a démarche. Admin only.

## Driving it with Capybara

Drive: `features/admin-onglets.rb` (SKILL.md § Drive).

Mutation on a throwaway hidden démarche and solution only (`Vérif verify-map <browser>`, deleted at the end). Preconditions: logged in.

- **Démarche in two tabs.** The démarche's page has its `Contexte` field and the tabs `Fiche`, `Solutions recommandées (<n>)`; the second shows `Ajouter une solution recommandée`.
- **Solution tabs.** Seven tabs in order; arrow right from `Fiche` selects `API/jeu de données fournis` and the hidden `onglet` field follows.
- **Save from Historique.** Fill `Nom` in `Fiche`, open `Historique`, `Enregistrer` → URL `?onglet=historique`, `Historique` selected, base has the new name.
- **Error opens Fiche.** Empty `Nom`, open `Historique`, `Enregistrer` → `doit être rempli`, `Fiche` selected.
- **375 px.** `?onglet=historique` opens that tab, no horizontal scroll.
- **Proof.** `tmp/verify/admin-onglets/`.

## Gotchas

- In Firefox a solution save takes about 8 s, past Capybara's 5 s wait: the drive waits 15 s after `Enregistrer`.
