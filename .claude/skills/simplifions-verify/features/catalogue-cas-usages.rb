require_relative '../harness'

def etiquettes(page, groupe) = page.find(:xpath, "//p[normalize-space()='#{groupe}\u00A0:']/following-sibling::ul[1]")

def compte(page) = page.find('[role=status]').text[/\d+/].to_i

def cliquer_tag(page, groupe, libelle)
  tag = etiquettes(page, groupe).find(:button, text: /\A#{libelle} \(\d+\)\z/)
  annonce = tag.text[/\((\d+)\)/, 1].to_i
  tag.click
  annonce
end

def focus_sur_les_resultats(page) = page.assert_selector('#resultats', focused: true)

def titres_des_filtres(page)
  { '/solutions' => 'Filtrer les solutions', '/demarches' => "Filtrer les cas d'usages" }.each do |chemin, titre|
    page.visit(chemin)
    h2 = page.find('h2', text: titre, exact_text: true, visible: :all)
    largeur = page.evaluate_script('arguments[0].getBoundingClientRect().width', h2)
    ecart = page.evaluate_script("document.querySelector('.fr-search-bar').getBoundingClientRect().top - document.querySelector('h1').getBoundingClientRect().bottom")
    raise "#{chemin} : titre de #{largeur} px, #{ecart.round} px entre le H1 et la recherche" unless largeur <= 1 && ecart < 60

    Verify.evidence('catalogue-cas-usages', page, "titre#{chemin.tr('/', '-')}", "#{chemin} titre_filtres=sr-only ecart_h1_recherche=#{ecart.round}px")
  end
end

def libelle_des_acteurs(page)
  page.visit('/demarches')
  page.assert_text(/Gérée par/)
  page.assert_text('Démarche à destination des')
  Verify.evidence('catalogue-cas-usages', page, 'tuile-demarche', 'tuile_demarche=gérée_par,démarche_à_destination')
  page.visit("/demarches/#{Demarche.visibles.joins(:types_acteurs, :vocabulaires).where(vocabulaires: { categorie: 'usager' }).first.slug}")
  page.assert_text(/Gérée par/)
  page.assert_text('Démarche à destination des')
  libelle_des_solutions(page)
end

def libelle_des_solutions(page)
  page.visit('/solutions')
  etiquettes(page, 'Solutions avec données des')
  etiquettes(page, 'Solutions à destination des')
  page.assert_no_text('Démarches gérées par')
  page.assert_text('Solution à destination de')
  page.assert_text('Solution intégrant des données des')
  Verify.evidence('catalogue-cas-usages', page, 'tuile-solution', 'page_demarche=gérée_par,démarche_à_destination filtres_solution=avec,à_destination tuile_solution=solution_à_destination,solution_intégrant')
  fiche_fournisseuse(page)
end

def fiche_fournisseuse(page)
  fournisseuse = Solution.visibles.fiches.joins(:vocabulaires).where(vocabulaires: { categorie: 'usager' }).distinct.find { it.donnees_affichees == :fournies }
  page.visit("/solutions/#{fournisseuse.slug}")
  page.assert_text('Solution fournissant des données des')
  Verify.evidence('catalogue-cas-usages', page, 'fiche-solution-fournisseuse', "fiche=#{fournisseuse.slug} solution_fournissant")
end

def vers_les_solutions(page)
  page.visit('/demarches')
  page.click_link 'Solutions référencées'
  page.assert_selector 'h1', exact_text: 'Solutions'
  page.visit('/demarches?q=march%C3%A9s+publics')
  en_base = Solution.catalogue('q' => 'marchés publics').count
  raise 'aucune solution ne répond à « marchés publics »' unless en_base.positive?

  page.assert_text(/Votre recherche correspond aussi à #{en_base} solutions? référencées?\./)
  page.click_link(en_base == 1 ? 'Voir la solution' : "Voir les #{en_base} solutions")
  page.assert_current_path(%r{\A/solutions\?q=march}, url: false)
  raise "annoncé #{en_base}, affiché #{compte(page)}" unless compte(page) == en_base

  Verify.evidence('catalogue-cas-usages', page, 'autre-catalogue', "solutions_annoncees=#{en_base} affichees=#{compte(page)} url=#{page.current_url[/\?.*/]}")
end

def aucun_resultat_au_clavier(page)
  page.visit('/demarches?q=march%C3%A9s+publics')
  zero = etiquettes(page, 'Démarches à destination des').find(:button, text: /\AParticuliers \(0\)\z/, disabled: true)
  raise 'tag (0) choisissable' unless zero.disabled?

  page.fill_in 'Recherche', with: 'zzzz'
  page.find_field('Recherche').send_keys(:enter)
  page.assert_selector('#resultats', focused: true, text: "Vous n'avez pas trouvé ce que vous cherchez ?")
  Verify.evidence('catalogue-cas-usages', page, 'aucun-resultat', 'tag_zero=grise focus=vous-n-avez-pas-trouve')
end

def filtres_des_articles(page)
  page.visit('/articles')
  tag = page.find('ul[aria-labelledby=titre-type-d-article]').find(:button, text: /\AGuide de base \(\d+\)\z/)
  annonce = tag.text[/\((\d+)\)/, 1]
  tag.send_keys(:enter)
  compteur = page.find('#resultats', focused: true, text: /\A#{annonce} articles? sur \d+\z/).text
  raise 'aucun tag grisé sur Articles' unless page.has_css?('button.fr-tag[disabled]', wait: 0)

  Verify.evidence('catalogue-cas-usages', page, 'articles', "compteur=#{compteur} focus=compteur")
end

def replis_sans_javascript
  page = Verify.session(javascript: false)
  page.visit('/demarches?types-de-simplification=dlnuf')
  choisi = page.find(:xpath, "//details[@open][summary[normalize-space()='Plus de filtres']]").find('button[aria-pressed=true]').text
  page.find('summary', text: 'Afficher les 5 autres').click
  page.find(:button, text: /\ATous les acteurs publics \(\d+\)\z/)
  Verify.evidence('catalogue-cas-usages', page, 'sans-js', "choisi_visible=#{choisi} autres_acteurs=ouverts")
ensure
  page&.quit
end

SOLUTION_RECHERCHEE = ['API, données, brique logicielle', 'Logiciel métier "clé en main"', 'Site de consultation'].freeze

def entrees_de_solution_recherchee(page)
  entrees = %w[/demarches /solutions].to_h do |chemin|
    page.visit(chemin)
    [chemin, etiquettes(page, 'Solution recherchée').all('.fr-tag').map { it.text.sub(/ \(\d+\)\z/, '') }]
  end
  raise "entrées #{entrees}" unless entrees.values.all?(SOLUTION_RECHERCHEE)
end

def solution_recherchee(page)
  entrees_de_solution_recherchee(page)
  annonce = cliquer_tag(page, 'Solution recherchée', 'Site de consultation')
  focus_sur_les_resultats(page)
  en_base = Solution.catalogue('categorie-de-solution' => 'portail-consultation').count
  raise "annoncé #{annonce}, affiché #{compte(page)}, en base #{en_base}" unless [annonce, compte(page)].all?(en_base)

  Verify.evidence('catalogue-cas-usages', page, 'solution-recherchee', "entrees=#{SOLUTION_RECHERCHEE.join(' | ')} site_de_consultation=#{compte(page)} en_base=#{en_base}")
  page.visit('/demarches')
end

Verify.drive(__FILE__) do |page|
  total = Verify.check('Open the list') do
    page.visit('/demarches')
    page.assert_selector 'h1', text: "Cas d'usages"
    page.find('[role=status]').text[/\d+/].to_i.tap { raise 'catalogue vide' unless it.positive? }
  end

  Verify.check('Card wording') { libelle_des_acteurs(page) }
  Verify.check('Filter heading') { titres_des_filtres(page) }
  Verify.check('Solution recherchée') { solution_recherchee(page) }

  recherche = Verify.check('Search') do
    page.fill_in 'Recherche', with: 'marchés publics'
    page.click_button 'Recherche'
    page.assert_current_path(/q=march/, url: false)
    page.find('[role=status]').text[/\d+/].to_i
  end

  facette = Verify.check('Facet') do
    annonce = cliquer_tag(page, 'Démarches à destination des', 'Entreprises')
    page.assert_current_path(/target-users=entreprises/, url: false)
    focus_sur_les_resultats(page)
    raise "tag annonçait #{annonce}, liste #{compte(page)}" unless annonce == compte(page)

    compte(page)
  end

  Verify.check('Proof') do
    attendu = Demarche.catalogue({ 'q' => 'marchés publics', 'target-users' => 'entreprises' }).count
    raise "compte #{facette} != base #{attendu}" unless facette == attendu

    Verify.evidence('catalogue-cas-usages', page, 'filtre',
      "total=#{total} recherche=#{recherche} recherche+entreprises=#{facette} base=#{attendu}")
  end

  cumul = Verify.check('Several') do
    cliquer_tag(page, 'Démarches à destination des', 'Associations')
    page.assert_current_path(/target-users=entreprises%2Cassociations/, url: false)
    attendu = Demarche.catalogue({ 'q' => 'marchés publics', 'target-users' => 'entreprises,associations' }).count
    raise "cumul #{compte(page)} != base #{attendu} ou < #{facette}" unless compte(page) == attendu && attendu >= facette

    Verify.evidence('catalogue-cas-usages', page, 'cumul', "entreprises=#{facette} entreprises+associations=#{attendu}")
    attendu
  end

  Verify.check('Actor') do
    page.find(:button, text: /\ACommunes et groupements \(\d+\)\z/).click
    page.assert_current_path(/fournisseurs-de-service=communes/, url: false)
    focus_sur_les_resultats(page)
    attendu = Demarche.catalogue({ 'q' => 'marchés publics', 'target-users' => 'entreprises,associations',
                                   'fournisseurs-de-service' => 'communes' }).count
    raise "acteur #{compte(page)} != base #{attendu}" unless compte(page) == attendu

    Verify.evidence('catalogue-cas-usages', page, 'acteur', "cumul+communes=#{attendu}")
  end

  Verify.check('Show more') do
    deplier = page.find('summary', text: 'Afficher les 5 autres')
    raise 'déjà ouvert' if page.has_css?('details[open] > summary', text: 'Afficher les 5 autres')

    deplier.click
    page.find(:button, text: /\ATous les acteurs publics \(\d+\)\z/).click
    page.assert_current_path(/fournisseurs-de-service=communes%2Ctout-acteurs-publics/, url: false)
    raise 'les autres acteurs se sont refermés' unless page.has_css?('details[open] > summary', text: 'Afficher les 5 autres')

    attendu = Demarche.catalogue({ 'q' => 'marchés publics', 'target-users' => 'entreprises,associations',
                                   'fournisseurs-de-service' => 'communes,tout-acteurs-publics' }).count
    raise "acteurs #{compte(page)} != base #{attendu}" unless compte(page) == attendu

    Verify.evidence('catalogue-cas-usages', page, 'afficher-plus', "communes+tous-acteurs-publics=#{attendu}")
  end

  Verify.check('Remove') do
    page.all('button[aria-pressed=true]').size.times do
      page.first('button[aria-pressed=true]').click
      focus_sur_les_resultats(page)
    end
    page.assert_no_selector('button[aria-pressed=true]')
    raise "après retrait : #{compte(page)} != recherche #{recherche}" unless compte(page) == recherche

    Verify.evidence('catalogue-cas-usages', page, 'retrait', "recherche=#{recherche} cumul=#{cumul} apres_retrait=#{compte(page)}")
  end

  Verify.check('Sort') do
    raise 'Trier visible avant tout changement' if page.has_button?('Trier', wait: 0.5)

    page.select 'Date de création', from: 'Trier par :'
    page.assert_selector(:button, 'Trier')
    page.select 'Pertinence', from: 'Trier par :'
    page.assert_no_selector(:button, 'Trier')
    page.select 'Date de création', from: 'Trier par :'
    page.click_button 'Trier'
    page.assert_current_path(/sort=-created/, url: false)
    page.assert_no_selector(:button, 'Trier')
    Verify.evidence('catalogue-cas-usages', page, 'tri', "url=#{page.current_url[/\?.*/]} bouton_trier=cache")
  end

  Verify.check('Other catalogue') { vers_les_solutions(page) }
  Verify.check('No result') { aucun_resultat_au_clavier(page) }
  Verify.check('Articles') { filtres_des_articles(page) }
  Verify.check('Without JavaScript') do
    page.quit
    replis_sans_javascript
  end
end
