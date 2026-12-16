require 'rails_helper'

RSpec.describe 'Cas d’usage : une donnée obtenue par une brique logicielle' do
  let(:page) { Capybara.string(response.body) }
  let(:dinum) { Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public') }
  let!(:marches) { Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true) }
  let!(:aides) { Demarche.create!(nom: 'Aides publiques', slug: 'aides-publiques', visible: true) }
  let!(:attestation) { Solution.create!(nom: 'Attestation fiscale', categorie: 'api') }
  let!(:pass_marche) { Solution.create!(nom: 'Pass marché', categorie: 'brique_logicielle', slug: 'pass-marche', visible: true) }
  let!(:profil_acheteur) { Solution.create!(nom: 'Profil acheteur X', categorie: 'logiciel_metier_cle_en_main', slug: 'profil-acheteur-x', visible: true) }

  before do
    [marches, aides].each { recommande_api_entreprise(it) }
    integre(pass_marche, attestation, demarches: [marches])
    integre(profil_acheteur, pass_marche)
  end

  def recommande_api_entreprise(demarche)
    api_entreprise = Solution.find_or_create_by!(nom: 'API Entreprise', categorie: 'brique_logicielle') { it.organisations = [dinum] }
    Integration.find_or_create_by!(integratrice: api_entreprise, integree: attestation, type_integration: 'expose')
    Recommandation.create!(demarche:, solution: api_entreprise, niveau: :niveau_2, visible: true, ordre: 1)
    Recommandation.create!(demarche:, solution: attestation, niveau: :niveau_1, visible: true)
  end

  def integre(integratrice, integree, demarches: [])
    Integration.create!(integratrice:, integree:, type_integration: 'consomme', statut: '✅ en production', demarches:)
  end

  def pass_marche_dans_connecteur(visible: true)
    connecteur = Solution.create!(nom: 'Connecteur', categorie: 'brique_logicielle', slug: 'connecteur', visible:)
    autre_api = Solution.create!(nom: 'Attestation sociale', categorie: 'api')
    Integration.create!(integratrice: Solution.find_by!(nom: 'API Entreprise'), integree: autre_api, type_integration: 'expose')
    Recommandation.create!(demarche: marches, solution: autre_api, niveau: :niveau_1, visible: true)
    integre(connecteur, autre_api, demarches: [marches])
    integre(pass_marche, connecteur, demarches: [marches])
  end

  def page_et_fenetres
    corps = response.body
    fenetres = Capybara.string(corps).all('dialog.fr-modal', visible: :all).map { ouvrir(it).native.to_html }
    [corps, *fenetres].join
  end

  def carte(nom) = page.find('.reco-card', text: /Via «\s+API Entreprise\s+»/).find('.solution-integratrice-card', text: nom, visible: :all)
  def fenetre(nom) = ouvrir(page.find("dialog.fr-modal##{carte(nom).find('button.solution-integratrice-card__oeil', visible: :all)['aria-controls']}", visible: :all))

  it 'donne au logiciel les API de Pass marché pour les marchés publics, en disant qu’il passe par Pass marché' do
    get demarche_path('marches-publics')

    expect(carte('Profil acheteur X').text(:all).squish).to include('1/1').and include('Via Pass marché')
    expect(carte('Profil acheteur X').find('a', text: 'Pass marché', visible: :all)[:href]).to eq('/solutions/pass-marche')
    expect(fenetre('Profil acheteur X').find('li', text: 'Attestation fiscale', visible: :all).text(:all).squish).to eq('Attestation fiscale : obtenue via Pass marché')
  end

  it 'nomme Pass marché sans lien dans la ligne dépliable, un lien dans un bouton échappant au lecteur d’écran' do
    attestation.update!(organisations: [dinum])

    get demarche_path('marches-publics')

    ligne = fenetre('Profil acheteur X').find('summary', text: 'Attestation fiscale', visible: :all)
    expect(ligne.text(:all).squish).to include('via Pass marché')
    expect(ligne).to have_no_css('a', visible: :all)
    expect(ligne.find(:xpath, '..')).to have_link('Pass marché', href: '/solutions/pass-marche', visible: :all)
  end

  it 'ne les lui donne pas pour les aides publiques, où les intégrations de Pass marché ne sont pas cochées' do
    get demarche_path('aides-publiques')

    expect(page.find('.reco-card', text: /Via «\s+API Entreprise\s+»/)).to have_no_text('Profil acheteur X')
  end

  describe 'logiciel intégrant aussi l’API en direct' do
    it 'dit sur la carte et dans la fenêtre qu’il l’intègre et qu’il l’obtient aussi par Pass marché, là où les deux sont cochés' do
      integre(profil_acheteur, attestation, demarches: [marches])

      get demarche_path('marches-publics')

      expect(carte('Profil acheteur X').text(:all).squish).to include('1/1').and include('API « API Entreprise » et via Pass marché')
      expect(carte('Profil acheteur X').find('a', text: 'Pass marché', visible: :all)[:href]).to eq('/solutions/pass-marche')
      expect(fenetre('Profil acheteur X').find('li', text: 'Attestation fiscale', visible: :all).text(:all).squish)
        .to eq('Attestation fiscale : intégrée API « API Entreprise » et via Pass marché')
    end

    it 'nomme Pass marché, avec un lien, dans le volet déplié de la ligne' do
      attestation.update!(organisations: [dinum])
      integre(profil_acheteur, attestation, demarches: [marches])

      get demarche_path('marches-publics')

      volet = fenetre('Profil acheteur X').find('summary', text: 'Attestation fiscale', visible: :all).find(:xpath, '..')
      expect(volet.find('summary', visible: :all).text(:all).squish).to include('intégrée API « API Entreprise » et via Pass marché')
      expect(volet).to have_link('Pass marché', href: '/solutions/pass-marche', visible: :all)
      expect(volet.text(:all).squish)
        .to include('La solution Profil acheteur X intègre l\'API « API Entreprise » en direct, et récupère aussi ces informations via Pass marché')
    end

    it 'le dit aussi sous la coche du tableau comparatif' do
      integre(profil_acheteur, attestation, demarches: [marches])
      kbis = Solution.create!(nom: 'Extrait Kbis', categorie: 'api')
      Integration.create!(integratrice: Solution.find_by!(nom: 'API Entreprise'), integree: kbis, type_integration: 'expose')
      Recommandation.create!(demarche: marches, solution: kbis, niveau: :niveau_1, visible: true)
      autre = Solution.create!(nom: 'Profil acheteur Y', categorie: 'logiciel_metier_cle_en_main', slug: 'profil-acheteur-y', visible: true)
      integre(autre, kbis, demarches: [marches])

      get demarche_path('marches-publics')

      cellule = page.find('table tbody tr', text: 'Profil acheteur X', visible: :all).find("td[headers$='-donnee-#{attestation.id}']", visible: :all)
      expect(cellule.text(:all).squish).to eq('Intégrée API « API Entreprise » et via Pass marché')
      expect(cellule.find('a', text: 'Pass marché', visible: :all)[:href]).to eq('/solutions/pass-marche')
    end

    it 'nomme Pass marché sur la carte quand une autre API du bouquet arrive en direct' do
      kbis = Solution.create!(nom: 'Extrait Kbis', categorie: 'api')
      Integration.create!(integratrice: Solution.find_by!(nom: 'API Entreprise'), integree: kbis, type_integration: 'expose')
      Recommandation.create!(demarche: marches, solution: kbis, niveau: :niveau_1, visible: true)
      integre(profil_acheteur, kbis, demarches: [marches])

      get demarche_path('marches-publics')

      expect(carte('Profil acheteur X').text(:all).squish).to include('2/2').and include('API « API Entreprise » et via Pass marché')
    end

    it 'parle de jeu de données, sur la carte comme dans la fenêtre, pour un jeu de données recommandé' do
      base = Solution.create!(nom: 'Base des marchés', categorie: 'base_de_donnees')
      recommandation = Recommandation.create!(demarche: marches, solution: base, niveau: :niveau_2, visible: true, ordre: 2)
      integre(pass_marche, base, demarches: [marches])
      integre(profil_acheteur, base, demarches: [marches])

      get demarche_path('marches-publics')

      carte = page.find("##{ActionView::RecordIdentifier.dom_id(recommandation)}").find('.solution-integratrice-card', text: 'Profil acheteur X', visible: :all)
      fenetre = ouvrir(page.find("dialog.fr-modal##{carte.find('button.solution-integratrice-card__oeil', visible: :all)['aria-controls']}", visible: :all))
      expect(carte.text(:all).squish).to include('jeu de données « Base des marchés » et via Pass marché')
      expect(fenetre.find('li', text: 'Base des marchés', visible: :all).text(:all).squish).to include('intégrée jeu de données « Base des marchés » et via Pass marché')
    end

    it 'ne parle pas de Pass marché sur une démarche où seule l’intégration en direct est cochée' do
      integre(profil_acheteur, attestation, demarches: [aides])

      get demarche_path('aides-publiques')

      expect(carte('Profil acheteur X').text(:all).squish).to include('1/1').and include('API intégrée')
      expect(carte('Profil acheteur X').text(:all)).not_to include('Pass marché')
    end
  end

  it 'suit une brique dans une brique, chaque maillon coché pour la démarche' do
    pass_marche_dans_connecteur

    get demarche_path('marches-publics')

    expect(carte('Profil acheteur X').text(:all).squish).to include('2/2').and include('Via Pass marché')
  end

  describe 'brique masquée' do
    it 'arrête la chaîne à une brique masquée au milieu, sans compter ce qu’elle obtient' do
      pass_marche_dans_connecteur(visible: false)

      get demarche_path('marches-publics')

      expect(carte('Profil acheteur X').text(:all).squish).to include('1/2').and include('Via Pass marché')
      expect(page_et_fenetres).not_to include('Connecteur')
    end

    it 'ne nomme ni ne compte Pass marché masquée, jusqu’à la publication de sa fiche' do
      pass_marche.update!(visible: false)
      get demarche_path('marches-publics')

      expect(page_et_fenetres).not_to include('Pass marché', 'Profil acheteur X')

      pass_marche.update!(visible: true)
      get demarche_path('marches-publics')

      expect(carte('Profil acheteur X').text(:all).squish).to include('1/1').and include('Via Pass marché')
    end
  end

  it 'range dans l’admin de la démarche le lien d’une brique vers une autre brique sous la carte de ce qu’elle obtient' do
    pass_marche_dans_connecteur
    sign_in Admin.create!(email: 'dorine@example.gouv.fr', password: 'mot-de-passe-solide')

    get "/admin/demarches/#{marches.id}/edit"

    carte = Recommandation.find_by!(demarche: marches, niveau: :niveau_2)
    fenetre = page.find("dialog#fenetre-integrations-#{ActionView::RecordIdentifier.dom_id(carte)}", visible: :all)
    expect(fenetre.all('label', visible: :all).map { it.text(:all).squish }).to include(a_string_starting_with('Pass marché (Brique technique) → Connecteur'))
    expect(page).to have_no_css('dialog#fenetre-integrations-rattachees-a-aucune-solution', visible: :all)
  end

  it 'ne tourne pas sans fin quand deux briques s’intègrent l’une l’autre' do
    connecteur = Solution.create!(nom: 'Connecteur', categorie: 'brique_logicielle', slug: 'connecteur', visible: true)
    integre(connecteur, attestation, demarches: [marches])
    integre(pass_marche, connecteur, demarches: [marches])
    integre(connecteur, pass_marche, demarches: [marches])

    get demarche_path('marches-publics')

    expect(carte('Profil acheteur X').text(:all).squish).to include('1/1')
  end
end
