# Formulaire solution adapté à sa catégorie

A solution's catégorie is one of the « Catégorie de solution » vocabulaire words, `API` and `Jeu de données` included: the radios carry the words' names in the order of the category keys, and a renamed word shows its new name with the same effect; the solution form has no `Catégorie de solution` checkboxes. A new solution starts with its catégorie alone (radios, `Continuer`); its form then shows only the fields of that catégorie: for `API` or `Jeu de données` the empty fiche fields (Slug, Title SEO, Rang, Site internet, URL de demande d’accès, Image principale, Légende de l’image, Description courte, Cette solution permet / ne permet pas) are hidden (`fr-hidden`) and disabled. The catégorie reads as text (`Catégorie de solution : …`); `Changer de catégorie` opens a modal where each catégorie says what it erases (`Efface : …`, which lists `Rang` among the fiche fields, or `Rien n’est effacé.`) and `Changer et enregistrer` saves the form with the new catégorie, keeping the common fields; a brique, logiciel or portail that becomes `API` keeps its page (`A une page solution` checked, nothing erased), refused while it still provides or uses an API. A published solution cannot become `Jeu de données`: that radio is disabled, the hint says to mask it first. An API has the box `A une page solution`, right under its catégorie: checking it says `Enregistrez pour que les nouveaux champs apparaissent.`, the save shows the fiche fields and gives it a public page; unchecking it on a published API leaves the box indeterminate with `Cliquez sur « Masquer »…`, and `Masquer` alone masks the API and erases its page fields. The current image is shown (alt = légende) with a `Retirer l’image` box and the hint `Formats acceptés : png, jpg, webp`. A private solution carries a `Privée` badge under its H1.

## Sub-features

- `formulaire-solution-mots` the radios are the « Catégorie de solution » words (renaming one: spec only); no category checkboxes on the form.
- `formulaire-solution-premiere-etape` the catégorie alone first, then the form of that catégorie; the left list's search and `État` filter carried through `Continuer` and the save.
- `formulaire-solution-categorie` `Changer de catégorie` modal: what each catégorie erases, `Changer et enregistrer`, `Jeu de données` refused for a published solution.
- `formulaire-solution-page` `A une page solution` on an API: message on check, fields after the save, public page; indeterminate box and `Masquer` to remove it.
- `formulaire-solution-image` current image (alt = légende), `Retirer l’image`, hint `Formats acceptés : png, jpg, webp`.
- `formulaire-solution-privee` `Privée` badge under the H1.

## How to get to it (user POV)

- `/admin/solutions/new` (`Ajouter une solution`), `/admin/solutions/<id>/edit` and `/admin/solutions`. Admin only.

## Driving it with Capybara

Drive: `features/admin-formulaire-solution.rb` (SKILL.md § Drive).

Preconditions: logged in; the drive works on a solution it creates (`Vérif verify-map <browser>`, Brique technique, image + légende, no organisation), the one it adds (`… ajoutée`) and an API (`… API`), and deletes them.

- **Privée.** Open the solution from the left list: badge under the H1.
- **Image.** Preview alt = légende, hint lists the formats.
- **Mots de catégorie.** `/admin/solutions/new`: the radio labels equal `Vocabulaire.choix_des_natures` names, `API` and `Jeu de données` among them; the solution's edit page has no `Catégorie de solution` fieldset.
- **Première étape.** `/admin/solutions/new`: no form fields, the catégorie radios; `Continuer` with none chosen → `Choisissez une catégorie.`; `API` then `Continuer` → `Catégorie de solution : API`, Description courte hidden and disabled; without typing anything, `Changer de catégorie`, `Logiciel métier`, `Changer et enregistrer` → the form comes back with `Catégorie de solution : Logiciel métier` and `Nom doit être rempli`, nothing created.
- **Filtres gardés.** From `/admin/solutions?q=verify-map&etat=masquees`, `Ajouter une solution`, `Brique technique`, `Continuer` → URL and left list keep `q` and `etat`; type a Nom, `Enregistrer` → the redirect keeps them too, the row exists in the database.
- **Catégorie.** On the solution: `Changer de catégorie` → the modal says `Rien n’est effacé.` under `API` and `Logiciel métier`, `Efface : …` under `Jeu de données`; `Annuler` closes it, nothing changes.
- **Publiée.** The same solution published (row set visible by the drive): `Jeu de données` disabled with the hint `Masquez d’abord la solution…`, `API` enabled.
- **One save.** Back to masked, `Changer de catégorie`, `API`, `Changer et enregistrer` → database: catégorie api, `a_une_fiche` true, name, légende and image kept; page `Catégorie de solution : API`, box `A une page solution` checked.
- **Page solution.** A new API (`… API`, public organisation): click `A une page solution` → `Enregistrez pour que les nouveaux champs apparaissent.`; `Enregistrer` → database `a_une_fiche` true with a slug, Description courte shown; published by the drive, `/solutions/<slug>` shows its H1; back on the fiche, click the box → it is indeterminate with `Cliquez sur « Masquer »…`; `Masquer` → `… enregistré.`, database not visible, `a_une_fiche` false, no slug, no brouillon.
- **Proof.** `tmp/verify/admin-formulaire-solution/`, including `etroit-320`.

## Gotchas

- Read-backs after a mutation go through `ActiveRecord::Base.uncached`.
- A failed run leaves the `Vérif verify-map` solution: the drive deletes it in `ensure`.
