# Simplifions

Rails 8 + PostgreSQL, DSFR. Langue du dépôt : français (commits, PR, code métier).

Le dépôt reçoit des contributions de personnes qui ne sont pas développeuses, assistées par IA : l'assistant explique ses choix en mots simples, annonce en une phrase sa lecture du ticket et le critère qu'il vérifiera avant d'écrire du code, et s'arrête pour demander quand deux lectures sont possibles.

## Début de session
Avant toute tâche, vérifier ; ne rien dire si tout est là, sinon signaler en mots simples avec la commande à taper :
- Plugins de `.claude/settings.json` : des skills `dsfr-skill:…` et `accessibility:…` figurent dans la session. Sinon : `/plugin install dsfr-skill@dsfr-skill` ou `/plugin install accessibility@rgaa-toolkit`, puis relancer Claude Code. Si le marketplace est inconnu, d'abord `/plugin marketplace add numerique-gouv/dsfr-skill` ou `/plugin marketplace add https://github.com/Isalafont/claude-skill-rgaa-dev.git`.
- Linear : un outil MCP lit un ticket. Sinon : `claude mcp add --transport http linear https://mcp.linear.app/mcp` dans un terminal, relancer Claude Code, puis `/mcp` pour se connecter.
- Docker : `docker compose ps` montre le service `web` en marche. Sinon : `make start` (première fois sur ce poste : `make install` avant) ; s'il dit que Docker ne tourne pas, ouvrir Docker Desktop.
- GitHub : `gh auth status` répond connecté. Sinon : `gh auth login` dans un terminal.

## Qui décide quoi
- On ne pose à la personne que des questions produit ou UX : ce que voit l'usager, le texte, le parcours.
- Un choix technique se tranche par les règles de cette page et s'explique en une phrase.
- Un doute technique qui reste va dans la description de la PR, pour le relecteur technique ; jamais en question à la personne.

## Commandes (Docker, sans Ruby installé)
- `make start` : site sur http://localhost:3000 ; `make` liste les autres commandes.
- Tests : `docker compose exec web bundle exec rspec` (un fichier : ajouter son chemin).
- Lint : `docker compose exec web bin/rubocop -a`.
- Après chaque étape : lint, puis les specs du fichier touché.

## Worktrees
- `bin/setup_worktree.sh <nom> [branche]` : crée `worktrees/<nom>` avec ses bases, son port et ses conteneurs, puis `make start` dedans.
- `bin/remove_worktree.sh <nom>` : arrête son site, supprime ses bases et le worktree.

## Simplicité
S'arrêter au premier échelon qui suffit :
1. Faut-il vraiment le faire ? Rien hors du ticket.
2. Rails ou le DSFR le font-ils déjà (`validates`, `normalizes`, scopes, composants `fr-*`) ?
3. Un composant, un helper, un partial du dépôt le fait-il déjà ?
4. Une ligne suffit-elle ?
5. Sinon : le minimum qui marche.

Supprimer plutôt qu'ajouter, simple plutôt que malin, le moins de fichiers possible. Un nouveau fichier dans `app/models/`, une gem, une table, un job, un moteur générique (YAML + classe) : pas d'accord préalable, mais toujours le signaler dans la description de la PR ; le relecteur technique le valide en revue. Minimal veut dire moins de code, pas moins correct : validation des entrées, perte de données, accessibilité et sécurité ne se négocient pas. À taille égale, prendre la solution qui gère le mieux les cas limites.

Formulaire ou liste admin en DSFR : regarder d'abord le `DsfrFormBuilder` de DataPass (`etalab/data_pass`, même équipe) et les gems installées (`ransack`, `kaminari`) ; une gem qui fait le travail s'ajoute et se signale dans la description de la PR.

## Où mettre le code (Rails standard)
- Contrôleur : lit les paramètres, charge, rend. Aucune règle métier.
- Modèle : règles métier, validations, scopes.
- `normalizes` s'applique aussi à `where` et `find_by` : sur une colonne filtrée par un scope, un normaliseur qui rend `nil` (`presence`) change le sens du scope ; préférer `strip`, et tester le scope avec la valeur brute.
- Deux tables liées par une même valeur (sans clé étrangère, ex. `solutions.categorie` et `vocabulaires.nature`) : une association `belongs_to … foreign_key:, primary_key:` préchargée avec `includes`, plutôt qu'un cache passé en argument aux méthodes et aux vues.
- Vue : affiche seulement. Morceau d'interface répété → composant dans `app/components/` (ex. `SolutionCardComponent`) ; mise en forme → helper.
- Import Grist et data.gouv : les interactors et organizers existants (`app/interactors/`, `app/organizers/`).
- Pas de nouvelle couche (service, form object, presenter) pour un seul usage : on extrait à la troisième répétition. Exception : un nouvel appel HTTP à un service externe vit dans un client, `app/clients/`, même pour un seul usage ; le modèle garde la règle métier.
- Un secret propre à l'app (DSN Sentry, clé d'API) vit dans ses credentials chiffrés (`Rails.application.credentials`), pas dans une variable posée par l'infra (very_ansible) : l'ops déploie l'app, il ne porte pas sa configuration.

## Interface
- DSFR d'abord : composants et utilitaires `fr-*` (plugin `dsfr-skill`). Une classe dans `application.css` seulement si aucun utilitaire ne convient.
- `hidden` ne masque pas un élément DSFR (`.fr-btn`, `.fr-grid-row`…) : utiliser la classe `fr-hidden`.
- Nouvelle page publique : route, spec de requête, et une entrée dans les deux plans du site (`sitemap.html.erb` et `sitemap.xml.erb`).
- Chaque vue créée ou modifiée passe `/accessibility:audit <fichier>` (plugin `accessibility`) avant la PR, puis de nouveau avant le push d'une correction de revue qui la touche.

## Tests et style
- Un spec s'écrit seulement quand il porte une intention venue d'ailleurs que du code (un bug reproduit, un parcours décrit dans le ticket, un cas à risque…) : la liste est dans `.claude/skills/simplifions-ship/red-green-commit.md` § When a step gets a test. Sinon, le parcours de la carte de vérif suffit comme preuve. Un spec qui casse alors qu'aucun changement de comportement n'est voulu se signale dans la PR, pour Thomas ; on ne le modifie jamais pour qu'il passe. Une page = `spec/requests/`.
- Tester le comportement visible, pas les associations ActiveRecord ni des fragments HTML exacts.
- RuboCop fait foi (`.rubocop.yml`) : guillemets simples hors interpolation, méthodes courtes.
- Une classe ne dépasse pas 200 lignes (RuboCop). Un changement qui la fait dépasser ne s'abandonne pas, et la limite ne se contourne pas (ni `# rubocop:disable`, ni changement de `.rubocop.yml` ou de `.rubocop_todo.yml`) : chercher d'abord ce que la classe porte et qui n'est pas à elle (de la mise en forme → un helper ; une règle sur une autre table → le modèle de cette table ; deux méthodes qui font presque la même chose → une seule). Déplacer des méthodes dans un concern seulement pour passer sous la limite n'est pas une solution. Si rien ne sort ainsi, c'est la seule exception au lint vert avant le premier push : pousser, ouvrir la PR en brouillon et écrire la question dans sa description, pour le relecteur technique.
- Pas de commentaire dans le code : un nom clair le remplace.
- Aucun document de travail dans le dépôt (PDF, maquette, export).

## Commits
- Partir d'une branche à jour : `git fetch && git rebase origin/main`.
- Chaque commit est une étape finie qui se lit seule dans `git log`. Un fichier ajouté puis retiré dans la même branche, un « fix suite review », un « WIP » ne doivent pas apparaître.
- Une correction d'un commit pas encore mergé va dans ce commit : `git commit --fixup <sha>`, puis `GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash origin/main`, puis `git push --force-with-lease`.
- Sujet : moins de 60 caractères, ce qui change pour le lecteur du site, en mots du domaine. Pas de préfixe `feat:` / `fix:`. Exemples du dépôt :
  - `Réserver un espace /admin aux administrateurs connectés`
  - `Signaler à l'admin pourquoi une ligne est refusée`
  - `Page de connexion en DSFR, messages Devise en français`
- Corps : vide par défaut ; une ou deux lignes seulement pour un pourquoi que le sujet ne dit pas. Jamais la liste des fichiers ni les étapes suivies. Aucun trailer.

## Pull requests
- Une PR = une fonctionnalité, utilisable seule une fois mergée.
- Titre : comme un sujet de commit. Corps : 1 à 3 lignes (ce que le relecteur obtient, la contrainte à connaître), puis `Closes <lien Linear>` ; sous `Closes`, quand le changement se voit sur le site, une ligne dit ce que le parcours dans l'app a montré (`simplifions-commit/pull-request.md`). Pas de titres, pas de plan de test.
- Avant le premier push : relire tout le diff (`git diff origin/main...`) contre cette page, tests et lint verts, page vérifiée dans Firefox, et dans Chrome aussi quand le changement touche du JavaScript ou du CSS.
