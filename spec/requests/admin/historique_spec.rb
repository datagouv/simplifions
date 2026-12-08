require 'rails_helper'

RSpec.describe 'Historique des fiches' do
  let(:admin) { Admin.create!(email: 'dorine@example.gouv.fr', password: 'mot-de-passe-solide') }

  before { sign_in admin }

  it 'note l’admin connecté comme auteur d’une modification' do
    demarche = Demarche.create!(nom: 'Aides')

    patch "/admin/demarches/#{demarche.id}", params: { demarche: { nom: 'Aides sociales' } }

    expect(demarche.versions.last.whodunnit).to eq(admin.id.to_s)
  end

  describe 'page historique' do
    def versions = response.parsed_body.css('main section').map { |version| [version.at_css('h2').text.squish, lignes_de(version)] }

    def lignes_de(version) = version.css('tbody tr').map { |ligne| ligne.css('th, td').map { |cellule| cellule.text.squish } }

    it 'liste les versions d’une solution, la plus récente d’abord, avec leur auteur et chaque champ changé' do
      solution = PaperTrail.request(whodunnit: admin.id.to_s) { Solution.create!(nom: 'API QF', categorie: 'api', cree_le: Time.zone.local(2026, 10, 1, 9)) }
      PaperTrail.request(whodunnit: 'Import Grist') { solution.update!(nom: 'API Quotient familial', france_connectee: true, legende_image: '') }

      get "/admin/historique/solutions/#{solution.id}"

      expect(response).to have_http_status(:ok)
      expect(versions.map(&:first)).to match([%r{\AModification par Import Grist le \d\d/\d\d/\d{4} à \d\d:\d\d\z}, /\ACréation par dorine@example.gouv.fr le /])
      expect(versions.first.last).to eq([['Nom', 'API QF', 'API Quotient familial'], ['API FranceConnectée', 'Non', 'Oui']])
      expect(versions.last.last).to include(['Catégorie de solution', 'Vide', 'API'], ['Date de création', 'Vide', '01/10/2026 à 09:00'])
      expect(versions.last.last.map(&:first)).not_to include('Id', 'Created at')
    end

    it 'montre les mots cochés sur une solution masquée, avant et après, par catégorie' do
      solution = Solution.create!(nom: 'Portail QF', vocabulaires: [vocabulaires(:type_api)])

      patch "/admin/solutions/#{solution.id}", params: { solution: { vocabulaire_ids: ['', vocabulaires(:type_portail_agent).id, vocabulaires(:type_formulaire_en_ligne).id] } }
      get "/admin/historique/solutions/#{solution.id}"

      expect(versions.first).to match([/\AModification par dorine@example.gouv.fr /, [['Type de solution', 'API', 'Formulaire en ligne, Portail agent']]])
    end

    it 'montre les mots cochés dans le brouillon d’une solution publiée, puis à sa publication' do
      solution = Solution.create!(nom: 'Portail QF', categorie: 'brique_logicielle', visible: true, vocabulaires: [vocabulaires(:type_api)])
      cases = { vocabulaire_ids: ['', vocabulaires(:type_portail_agent).id] }

      patch "/admin/solutions/#{solution.id}", params: { solution: cases }
      patch "/admin/solutions/#{solution.id}", params: { solution: cases.merge(visible: '1') }
      get "/admin/historique/solutions/#{solution.id}"

      expect(versions.first(2).map(&:last)).to eq([[['Type de solution', 'API', 'Portail agent']]] * 2)
    end

    it 'nomme le type de recommandation comme le formulaire' do
      recommandation = Recommandation.create!(demarche: Demarche.create!(nom: 'Aides'), solution: Solution.create!(nom: 'API QF', categorie: 'api'), niveau: :niveau_1)
      recommandation.update!(niveau: :niveau_2)

      get "/admin/historique/recommandations/#{recommandation.id}"

      expect(versions.first.last).to eq([['Type de recommandation', 'Donnée utile (API ou jeu de données)', 'Solution recommandée']])
    end

    it 'mène de la fiche à son historique par le fil d’Ariane' do
      solution = Solution.create!(nom: 'API QF', categorie: 'api')
      get "/admin/historique/solutions/#{solution.id}"

      liens = response.parsed_body.css('.fr-breadcrumb__list a').map { |lien| [lien.text, lien['href']] }
      expect(liens).to eq([['Administration', '/admin'], ['Solutions', '/admin/solutions'],
                           ['API QF (API)', "/admin/solutions/#{solution.id}/edit"], ['Historique', nil]])
    end

    it 'dit qu’une fiche n’a pas encore de version' do
      demarche = PaperTrail.request(enabled: false) { Demarche.create!(nom: 'Aides') }
      get "/admin/historique/demarches/#{demarche.id}"

      expect(response.parsed_body.at_css('main').text).to include('Aucune version enregistrée pour cette fiche.')
    end

    it 'refuse une table hors de l’administration' do
      get "/admin/historique/admins/#{admin.id}"

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'zone Historique de la fiche' do
    def zone_historique = response.parsed_body.at_css('section[aria-labelledby="historique-de-la-fiche"]')

    def lien_historique = zone_historique.at_css('a:contains("Voir l’historique")')

    [Demarche, Solution].each do |modele|
      it "ne donne qu’une date de création à une fiche #{modele.table_name} venue du Grist" do
        fiche = PaperTrail.request(whodunnit: 'Import Grist') do
          modele.create!(nom: 'Aides', grist_id: 'Cas_d_usages:1', cree_le: Time.zone.local(2025, 9, 29), modifie_le: Time.zone.local(2026, 10, 5))
        end

        get "/admin/#{modele.table_name}/#{fiche.id}/edit"

        expect(zone_historique.text.squish).to eq('Historique Création 29/09/2025 Dernière modification 05/10/2026 Voir l’historique')
      end
    end

    it 'mène chaque fiche à son historique' do
      api_qf = Solution.create!(nom: 'API QF', categorie: 'api')
      lignes = { 'demarches' => Demarche.create!(nom: 'Aides'), 'solutions' => api_qf,
                 'recommandations' => Recommandation.create!(demarche: Demarche.create!(nom: 'Cantine'), solution: api_qf, niveau: :niveau_1),
                 'integrations' => Integration.create!(integratrice: Solution.create!(nom: 'Bouquet'), integree: api_qf, type_integration: 'consomme'),
                 'organisations' => Organisation.create!(nom: 'DINUM'), 'types_acteurs' => TypeActeur.create!(nom: 'Communes'),
                 'vocabulaires' => Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager') }

      lignes.each do |chemin, ligne|
        get "/admin/#{chemin}/#{ligne.id}/edit"
        expect(lien_historique['href']).to eq("/admin/historique/#{chemin}/#{ligne.id}"), chemin
      end
    end

    it 'ne mène à aucun historique depuis une fiche sans version' do
      demarche = PaperTrail.request(enabled: false) { Demarche.create!(nom: 'Aides') }
      get "/admin/demarches/#{demarche.id}/edit"

      expect(lien_historique).to be_nil
    end
  end
end
