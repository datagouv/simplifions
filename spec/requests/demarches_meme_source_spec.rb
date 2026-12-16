require 'rails_helper'

RSpec.describe 'Cas d’usage : une même donnée obtenue par un autre chemin' do
  let(:page) { Capybara.string(response.body) }
  let(:dinum) { Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public') }

  def bouquet(nom, demarche, *apis)
    bouquet = Solution.create!(nom:, categorie: 'brique_logicielle', organisations: [dinum])
    apis.each { Integration.create!(integratrice: bouquet, integree: it, type_integration: 'expose') }
    Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true, ordre: 1)
    apis.each { Recommandation.create!(demarche:, solution: it, niveau: :niveau_1, visible: true) }
  end

  def integratrice(nom, categorie, demarche, *integrees)
    solution = Solution.create!(nom:, categorie:, slug: nom.parameterize, visible: true)
    integrees.each do |integree|
      Integration.create!(integratrice: solution, integree:, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
    end
  end

  def redistribue(api, *sources) = sources.each { Integration.create!(integratrice: api, integree: it, type_integration: 'redistribue') }

  def carte(recommandee, nom) = page.find('.reco-card', text: /Via «\s+#{recommandee}\s+»/).find('.solution-integratrice-card', text: nom, visible: :all)
  def fenetre(recommandee, nom) = ouvrir(page.find("dialog.fr-modal##{carte(recommandee, nom).find('button.solution-integratrice-card__oeil', visible: :all)['aria-controls']}", visible: :all))
  def ligne(recommandee, nom, donnee) = fenetre(recommandee, nom).find('li', text: donnee, visible: :all).text(:all).squish

  describe 'l’Annuaire des entreprises, qui intègre l’API Sirene de l’Insee que redistribue l’API Entreprise' do
    let!(:demarche) { Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true) }

    before do
      sirene_insee = Solution.create!(nom: 'API Sirene (Insee)', categorie: 'api', uid_datagouv: 'sirene-insee', datagouv_organisation: 'Insee')
      sirene_entreprise = Solution.create!(nom: 'API Entreprise · Sirene', categorie: 'api', uid_datagouv: 'sirene-entreprise', datagouv_organisation: 'DINUM')
      attestation = Solution.create!(nom: 'Attestation fiscale', categorie: 'api')
      redistribue(sirene_entreprise, sirene_insee)
      bouquet('API Entreprise', demarche, sirene_entreprise, attestation)
      integratrice('Annuaire des entreprises', 'site_de_consultation', demarche, sirene_insee, attestation)

      get demarche_path('marches-publics')
    end

    it 'a le point de la donnée Sirene, et la modale dit par quelle API, la tuile restant celle d’une solution qui intègre l’API Entreprise' do
      expect(carte('API Entreprise', 'Annuaire des entreprises').text(:all).squish).to include('2/2').and include('API « API Entreprise »')
      expect(carte('API Entreprise', 'Annuaire des entreprises').text(:all)).not_to include('Via ')
      expect(ligne('API Entreprise', 'Annuaire des entreprises', 'API Entreprise · Sirene')).to start_with('API Entreprise · Sirene : obtenue via API Sirene (Insee)')
      expect(ligne('API Entreprise', 'Annuaire des entreprises', 'Attestation fiscale')).to eq('Attestation fiscale : intégrée')
    end

    it 'résume sur la tuile les autres API par lesquelles passe l’Annuaire, la fenêtre les nommant toujours' do
      sirene_partielle = Solution.create!(nom: 'API Sirene partielle (Insee)', categorie: 'api')
      redistribue(sirene_partielle, Solution.find_by!(nom: 'API Sirene (Insee)'))
      redistribue(Solution.find_by!(nom: 'API Entreprise · Sirene'), sirene_partielle)
      Integration.create!(integratrice: Solution.find_by!(nom: 'Annuaire des entreprises'), integree: sirene_partielle,
        type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])

      get demarche_path('marches-publics')

      tuile = carte('API Entreprise', 'Annuaire des entreprises').text(:all).squish
      expect(tuile).to include('API « API Entreprise » et via d\'autres API')
      expect(tuile).not_to include('API Sirene')
      expect(ligne('API Entreprise', 'Annuaire des entreprises', 'API Entreprise · Sirene')).to include('API Sirene (Insee)').and include('API Sirene partielle (Insee)')
    end

    it 'parle d’autres sources sur la tuile quand l’Annuaire passe aussi par une brique logicielle' do
      brique = Solution.create!(nom: 'Pass marché', categorie: 'brique_logicielle', slug: 'pass-marche', visible: true)
      Integration.create!(integratrice: brique, integree: Solution.find_by!(nom: 'API Entreprise · Sirene'),
        type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      Integration.create!(integratrice: Solution.find_by!(nom: 'Annuaire des entreprises'), integree: brique,
        type_integration: 'consomme', statut: '✅ en production')

      get demarche_path('marches-publics')

      expect(carte('API Entreprise', 'Annuaire des entreprises').text(:all).squish).to include('API « API Entreprise » et via d\'autres sources')
    end

    it 'ne compte pas l’API Sirene de l’Insee quand son intégration n’est pas cochée pour la démarche' do
      Integration.consomme.find_by!(integree: Solution.find_by!(nom: 'API Sirene (Insee)')).update!(demarches: [])

      get demarche_path('marches-publics')

      expect(carte('API Entreprise', 'Annuaire des entreprises').text(:all).squish).to include('1/2')
    end

    it 'donne sur la page du bouquet le score de la page de la démarche, à la solution qui intègre une de ses API' do
      Solution.find_by!(nom: 'API Entreprise').update!(slug: 'api-entreprise', visible: true)

      get solution_path('api-entreprise')

      tuile = page.find('#solutions-integratices li', text: 'Annuaire des entreprises')
      expect(tuile.find('.cas-usage-card', text: 'Marchés publics').text.squish).to include('2/2')
    end

    it 'décrit dans le volet l’API recommandée, puis le chemin, puis l’API que la solution utilise vraiment' do
      volet = fenetre('API Entreprise', 'Annuaire des entreprises').find('li', text: 'API Entreprise · Sirene', visible: :all)

      expect(volet.find('details > div', visible: :all).text(:all).squish).to eq(
        'Producteur : DINUM Voir sur data.gouv.fr API Entreprise · Sirene - nouvelle fenêtre ' \
        'La solution Annuaire des entreprises récupère ces informations via API Sirene (Insee) : ' \
        'Producteur : Insee Voir sur data.gouv.fr API Sirene (Insee) - nouvelle fenêtre'
      )
      expect(volet.all('details > div a', visible: :all).pluck(:href))
        .to eq(['https://www.data.gouv.fr/fr/dataservices/sirene-entreprise', 'https://www.data.gouv.fr/fr/dataservices/sirene-insee'])
    end
  end

  describe 'le CDAP, qui lit le SI CAF, une des deux sources du quotient familial d’API Particulier' do
    let!(:demarche) { Demarche.create!(nom: 'Tarification sociale', slug: 'tarification-sociale', visible: true) }

    before do
      quotient_familial = Solution.create!(nom: 'Quotient familial', categorie: 'api', uid_datagouv: 'qf', datagouv_organisation: 'DINUM')
      si_caf = Solution.create!(nom: 'SI CAF', categorie: 'systeme_source', organisations: [Organisation.create!(nom: 'Cnaf', public_ou_prive: 'Public')])
      redistribue(quotient_familial, si_caf, Solution.create!(nom: 'SI MSA', categorie: 'systeme_source'))
      bouquet('API Particulier', demarche, quotient_familial)
      integratrice('CDAP', 'site_de_consultation', demarche, si_caf)

      get demarche_path('tarification-sociale')
    end

    it 's’affiche sous API Particulier, qu’il n’intègre pas, en disant qu’il passe par la source directement, partiellement' do
      expect(carte('API Particulier', 'CDAP').text(:all).squish).to include('Via la source directement (SI CAF)')
    end

    it 'montre la démarche sur la page du CDAP, avec le lien pour comparer les solutions' do
      get solution_path('cdap')

      cas_d_usage = page.find('#cas-usages-simplifiables').find(:xpath, '..')
      expect(cas_d_usage).to have_text('Tarification sociale')
      expect(cas_d_usage).to have_link('Comparer avec les autres solutions', href: '/demarches/tarification-sociale#solutions-integratrices')
    end

    it 'ne le liste pas sur la page d’API Particulier, dont il n’intègre aucune API' do
      Solution.find_by!(nom: 'API Particulier').update!(slug: 'api-particulier', visible: true)

      get solution_path('api-particulier')

      expect(page).to have_no_css('#solutions-integratices', text: 'CDAP')
    end

    it 'montre le chemin sous la donnée volet fermé, et sous les informations de l’API recommandée volet ouvert' do
      volet = fenetre('API Particulier', 'CDAP').find('li', text: 'Quotient familial', visible: :all)
      chemin = 'via la source directement (SI CAF) · partiel : sans SI MSA'

      expect(volet.find('summary .mention-du-chemin--volet-ferme', visible: :all).text(:all).squish).to eq(chemin)
      expect(volet.find('details > div', visible: :all).text(:all).squish).to eq(
        'Producteur : DINUM Voir sur data.gouv.fr Quotient familial - nouvelle fenêtre ' \
        'La solution CDAP récupère les informations de cette API, en étant branchée à la source directement (SI CAF) · partiel : sans SI MSA'
      )
    end
  end

  describe 'une démarche qui recommande la source et l’API qui la redistribue' do
    let!(:demarche) { Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true) }

    before do
      sirene_insee = Solution.create!(nom: 'API Sirene (Insee)', categorie: 'api')
      sirene_entreprise = Solution.create!(nom: 'API Entreprise · Sirene', categorie: 'api')
      redistribue(sirene_entreprise, sirene_insee)
      bouquet('API Entreprise', demarche, sirene_entreprise)
      Recommandation.create!(demarche:, solution: sirene_insee, niveau: :niveau_2, visible: true, ordre: 2)
      integratrice('Acheteza', 'logiciel_metier_cle_en_main', demarche, sirene_insee)
      integratrice('Sans Sirene', 'logiciel_metier_cle_en_main', demarche)

      get demarche_path('marches-publics')
    end

    it 'coche les deux lignes pour la solution qui a la donnée par l’un des chemins : 2/2' do
      expect(Demarche.find(demarche.id).couverture(Solution.find_by!(nom: 'Acheteza'))).to eq([2, 2])
      expect(Demarche.find(demarche.id).couverture(Solution.find_by!(nom: 'Sans Sirene'))).to eq([0, 2])
    end
  end
end
