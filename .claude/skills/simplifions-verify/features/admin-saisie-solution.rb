require_relative '../harness'

DOSSIER = 'admin-saisie-solution'.freeze
IMAGE = 'app/assets/images/articles/api-franceconnectees-donnees-personnelles.png'.freeze

PANNEAUX = { 'API/jeu de données fournis' => 'api-fournies', 'API et données intégrées' => 'api-integrees',
             'Solutions qui l’intègrent' => 'integratrices' }.freeze

def integrations_liees(page)
  PANNEAUX.select { |onglet, _| page.has_selector?('[role=tab]', text: /\A#{onglet}/, wait: 0) }.to_h do |onglet, panneau|
    Verify.onglet(page, onglet)
    choisies = page.find("#onglet-#{panneau}-panneau table").all('tbody tr [data-choix-filtrable-target=filtre]', visible: :all)
    [page.find("#onglet-#{panneau}-panneau h2").text, choisies.map(&:value).compact_blank]
  end
end

def solutions_integrees(page)
  return [] unless page.has_selector?('[role=tab]', text: /\ASolutions qu’elle intègre/, wait: 0)

  Verify.onglet(page, 'Solutions qu’elle intègre')
  page.find('#onglet-solutions-integrees-panneau').all('li').map { it.text.split(' — via ').first }
end

def elements_lies(page)
  lies = integrations_liees(page).merge('Solutions qu’elle intègre' => solutions_integrees(page))
  Verify.onglet(page, 'Recommandée dans')
  lies.merge('Recommandée dans' => page.find('#onglet-recommandee-dans-panneau').all('a').map(&:text)).reject { |_, liens| liens.empty? }
end

def fournisseuses_en_base(solution)
  Integration.fournisseuses_des_api_integrees_par(solution).par_libelle_admin_de(:integratrice).map { it.integratrice.libelle_admin }
end

def cases_des_types(page) = page.find('legend', text: 'Type de solution').find(:xpath, '..')

def types_coches(page) = cases_des_types(page).all('input:checked', visible: :all).map { it.find(:xpath, '..').find('label', visible: :all)[:textContent].strip }

def ajouter_un_type(page, nom)
  page.visit('/admin/vocabulaires/new')
  page.fill_in 'Nom', with: nom
  page.fill_in 'Slug', with: nom.parameterize
  page.select 'Type de solution', from: 'Catégorie'
  page.click_button 'Enregistrer'
  page.assert_text "« #{nom} » enregistré."
  Verify.evidence(DOSSIER, page, 'nouveau-type', "base=#{Vocabulaire.categorie_type_solution.find_by!(nom:).slice(:nom, :categorie)}")
end

def types_en_base(solution) = ActiveRecord::Base.uncached { Solution.find(solution.id).types_solution }

def creer_solution(nom, api, demarche)
  solution = Solution.new(nom:, categorie: 'brique_logicielle', legende_image: 'Écran de vérification',
    organisations: [Organisation.where(public_ou_prive: 'Public').order(:id).first])
  solution.image.attach(io: Rails.root.join(IMAGE).open, filename: 'verif.png')
  solution.save!
  Integration.create!(integratrice: solution, integree: api, type_integration: 'consomme')
  Recommandation.create!(demarche:, solution:, niveau: :niveau_2)
  solution
end

def fiche(page, solution, attendu)
  page.visit("/admin/solutions/#{solution.id}/edit")
  legende = page.find_field('Légende de l’image')
  aide = page.find('label[for=solution_retirer_image] .fr-hint-text').text
  lies = elements_lies(page)
  raise "legende=#{legende.tag_name}/#{legende[:type]} aide=#{aide} lies=#{lies}" unless
    legende[:type] == 'text' && aide == 'L’image sera retirée à l’enregistrement.' && lies == attendu

  Verify.evidence(DOSSIER, page, 'fiche', "legende=#{legende.tag_name}[type=#{legende[:type]}] aide_retirer=#{aide} lies=#{lies}")
end

def integratrices_en_base(api)
  api.integrations_comme_integree.consomme.par_libelle_admin_de(:integratrice).map { |integration| integration.integratrice.libelle_admin.squish }
end

def autre_cote(page, api, solution)
  page.visit("/admin/solutions/#{api.id}/edit")
  page.assert_selector 'h1', text: api.libelle_admin
  integratrices = elements_lies(page)['Solutions qui l’intègrent']
  base = integratrices_en_base(api)
  raise "integratrices #{integratrices.size}/#{base.size} manquantes #{base - integratrices} en trop #{integratrices - base}" unless integratrices == base && integratrices.include?(solution.libelle_admin)

  Verify.evidence(DOSSIER, page, 'api-liee', "url=#{page.current_path} integratrices_page=#{integratrices.size} base=#{base.size} inclut_verif=true")
end

def libelles_des_types(page, solution)
  page.visit("/admin/solutions/#{solution.id}/edit")
  libelles = cases_des_types(page).all('.fr-label', visible: :all).map { |label| label[:textContent].strip }
  attendus = Vocabulaire.categorie_type_solution.ranges.pluck(:nom)
  raise "cases #{libelles} attendu #{attendus}" unless libelles == attendus

  libelles
end

def cocher_deux_types(page, libelles, nouveau)
  page.check 'Portail agent', allow_label_click: true
  page.check nouveau, allow_label_click: true
  page.find_field('Portail agent', visible: :all).execute_script('this.focus()')
  page.send_keys(:tab)
  aide = page.evaluate_script('document.activeElement.textContent').strip
  page.send_keys(:tab)
  focus = page.evaluate_script('document.activeElement.labels?.[0]?.textContent')&.strip
  suivant = libelles[libelles.index('Portail agent') + 1]
  raise "Tab après Portail agent sur #{aide.inspect} puis #{focus.inspect}, attendu sa fiche puis #{suivant}" unless
    aide == 'Fiche de Portail agent (nouvel onglet)' && focus == suivant

  Verify.evidence(DOSSIER, page, 'cases-cochees', "cases=#{libelles.size} cochees=#{types_coches(page)} tab_apres_portail_agent=#{aide}|#{focus}")
end

def enregistrer_types(page, solution, etape, attendu)
  page.click_button 'Enregistrer'
  page.assert_text 'enregistré'
  raise "base #{etape} #{types_en_base(solution)}" unless types_en_base(solution) == attendu

  Verify.evidence(DOSSIER, page, etape, "base=#{types_en_base(solution)} cochees_page=#{types_coches(page)}")
end

def historique_des_types(page, solution, type)
  page.visit("/admin/historique/solutions/#{solution.id}")
  version = page.first('main section')
  titre = version.find('h2').text
  ligne = version.all('tbody tr').map { |rangee| rangee.all('th, td').map(&:text) }.find { it.first == 'Type de solution' }
  raise "titre=#{titre} ligne=#{ligne}" unless titre.start_with?("Modification par #{Verify::ADMIN[:email]}") && ligne == ['Type de solution', "Portail agent, #{type}", type]

  Verify.evidence(DOSSIER, page, 'historique-types', "titre=#{titre} ligne=#{ligne}")
end

def etroit(page, solution)
  page.current_window.resize_to(320, 1024)
  page.visit("/admin/solutions/#{solution.id}/edit")
  Verify.evidence(DOSSIER, page, 'etroit-320', "defilement_horizontal=#{page.evaluate_script('document.documentElement.scrollWidth > innerWidth')}")
  page.current_window.resize_to(1280, 1024)
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  type = "#{nom} type"
  api = Solution.visibles.categorie_api.where(id: Integration.expose.parues.select(:integree_id)).joins(:integrations_comme_integree).distinct.order(:id).first
  demarche = Demarche.visibles.order(:id).first
  solution = creer_solution(nom, api, demarche)
  Verify.login(page)
  Verify.check('Fiche') do
    fiche(page, solution, { 'API et données intégrées' => [api.libelle_admin], 'Solutions qu’elle intègre' => fournisseuses_en_base(solution),
                            'Recommandée dans' => [demarche.titre] })
  end
  Verify.check('Other side') { autre_cote(page, api, solution) }
  Verify.check('New type') { ajouter_un_type(page, type) }
  Verify.check('Types') do
    libelles = libelles_des_types(page, solution)
    raise "nouveau mot pas en dernier : #{libelles}" unless libelles.last == type

    cocher_deux_types(page, libelles, type)
    enregistrer_types(page, solution, 'enregistre', ['Portail agent', type])
    page.uncheck 'Portail agent', allow_label_click: true
    enregistrer_types(page, solution, 'decoche', [type])
  end
  Verify.check('History') { historique_des_types(page, solution, type) }
  Verify.check('Proof') do
    etroit(page, solution)
    Verify.logout(page)
  end
ensure
  Solution.where(nom:).destroy_all
  Vocabulaire.where(nom: type).destroy_all
end
