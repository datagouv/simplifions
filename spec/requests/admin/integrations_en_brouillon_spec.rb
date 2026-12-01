require 'rails_helper'

RSpec.describe 'Intégrations d’une solution publiée, en attente de sa publication' do
  let(:admin) { Admin.create!(email: 'dorine@example.gouv.fr', password: 'mot-de-passe-solide') }
  let!(:demarche) { Demarche.create!(nom: 'Aides', slug: 'aides', visible: true) }
  let!(:api_qf) { Solution.create!(nom: 'API QF', categorie: 'api', visible: true, uid_datagouv: 'qf123') }
  let!(:acheteza) { Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', slug: 'acheteza', visible: true) }
  let!(:integration) do
    Recommandation.create!(demarche:, solution: api_qf, niveau: :niveau_2, visible: true)
    Integration.create!(integratrice: acheteza, integree: api_qf, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
  end

  before { sign_in admin }

  def page = response.parsed_body
  def fiche(solution) = get("/admin/solutions/#{solution.id}/edit").then { page }
  def ligne_de_la_fiche(solution) = fiche(solution).at_css("tr##{ActionView::RecordIdentifier.dom_id(integration)}")
  def flux(cible) = Nokogiri::HTML5.fragment(response.body).css('turbo-stream').find { it['target'] == cible }
  def ligne_rendue_sur_place = Nokogiri::HTML5.fragment(flux(ActionView::RecordIdentifier.dom_id(integration)).at_css('template').inner_html)
  def sur_la_page_de_la_solution? = get('/solutions/acheteza').then { response.body.include?('dataservices/qf123') }
  def dans_la_couverture_de_la_demarche? = get('/demarches/aides').then { page.css('.reco-card').text.include?('Acheteza') }
  def pages_publiques = { page_de_la_solution: sur_la_page_de_la_solution?, couverture_de_la_demarche: dans_la_couverture_de_la_demarche? }
  def en_ligne = { page_de_la_solution: true, couverture_de_la_demarche: true }
  def hors_ligne = { page_de_la_solution: false, couverture_de_la_demarche: false }
  def sections_de_la_solution = get('/solutions/acheteza').then { page.css('h2[id^=donnees-api]').map { it.text.squish } }
  def retirer = delete("/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integrees' })
  def publier(solution) = patch("/admin/solutions/#{solution.id}", params: { solution: { visible: '1' } })
  def abandonner(solution) = patch("/admin/solutions/#{solution.id}/abandonner_brouillon")

  describe 'retrait' do
    it 'garde en ligne l’intégration retirée depuis la fiche, barrée avec « Retirée · à publier » et « Remettre », jusqu’à la publication' do
      expect(pages_publiques).to eq(en_ligne)

      retirer
      expect(response).to have_http_status(:ok)
      expect(flux('message-integrations').text.squish).to eq('« Acheteza (Logiciel métier) → API QF (API) (intégrée) » : brouillon enregistré, non publié.')
      expect(Integration.exists?(integration.id)).to be(true)
      expect(pages_publiques).to eq(en_ligne)

      ligne = ligne_de_la_fiche(acheteza)
      expect(ligne['class']).to include('retiree')
      expect(ligne.at_css('s').text).to eq('API QF (API)')
      expect(ligne.at_css('.fr-badge.fr-badge--warning').text.squish).to eq('Retirée · à publier')
      expect(ligne.css('button').map { it.text.squish }).to eq(['Remettre l’intégration Acheteza (Logiciel métier) → API QF (API) (intégrée)'])
      expect(ligne.css('select')).to be_empty
    end

    it 'remet l’intégration retirée avec « Remettre » de la ligne rendue sur place, le focus suivant le bouton, sans rien laisser à publier' do
      retirer
      bouton = ligne_rendue_sur_place.at_css('button')
      expect(bouton).to have_attribute('autofocus')
      formulaire = fiche(acheteza).at_css("form##{bouton['form']}")
      champs = formulaire.css('input[type=hidden]').to_h { [it['name'], it['value']] }
      patch formulaire['action'], params: champs.merge(bouton['name'] => bouton['value']), as: :turbo_stream
      expect(response).to have_http_status(:ok)
      expect(integration.reload.brouillon).to be_nil
      expect(ligne_rendue_sur_place.css('button[autofocus]').map { it.text.squish }).to eq(['Supprimer l’intégration Acheteza (Logiciel métier) → API QF (API) (intégrée)'])

      ligne = ligne_de_la_fiche(acheteza)
      expect(ligne['class'].to_s).not_to include('retiree')
      expect(ligne.css('select')).not_to be_empty
    end

    it 'supprime l’intégration retirée à la publication de la solution' do
      retirer
      publier(acheteza)
      expect(Integration.exists?(integration.id)).to be(false)
      expect(pages_publiques).to eq(hors_ligne)
    end

    it 'remet l’intégration retirée à l’abandon du brouillon de la solution' do
      retirer
      abandonner(acheteza)
      expect(integration.reload.brouillon).to be_nil
      expect(pages_publiques).to eq(en_ligne)
      expect(ligne_de_la_fiche(acheteza)['class'].to_s).not_to include('retiree')
    end

    it 'ouvre la page de l’intégration retirée, dont le brouillon s’abandonne depuis sa solution' do
      retirer
      get "/admin/integrations/#{integration.id}/edit"
      expect(response).to have_http_status(:ok)
      etat = page.at_css(ETAT_DE_LA_FICHE)
      expect(etat.text.squish).to include('Brouillon non publié')
      expect(etat.css('button').map { it.text.squish }).not_to include('Abandonner le brouillon')
    end

    it 'supprime tout de suite quand les deux solutions sont masquées' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      retirer
      expect(Integration.exists?(integration.id)).to be(false)
    end

    it 'nomme le retrait dans l’historique de l’intégration' do
      retirer
      get "/admin/historique/integrations/#{integration.id}"
      expect(response.body).to include('Retirée')
      expect(response.body).not_to include('Retiree')
    end
  end

  describe 'publication refusée' do
    it 'garde la solution telle qu’en ligne quand une intégration de son brouillon n’est plus valide' do
      integration.update!(brouillon: { 'statut' => 'inconnu', 'porteuse_id' => acheteza.id })
      patch "/admin/solutions/#{acheteza.id}", params: { solution: { visible: '1', nom: 'Acheteza 2' } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('ne peut pas être publiée : Statut de l’intégration doit être choisi dans la liste')
      expect(acheteza.reload.nom).to eq('Acheteza')
      expect(integration.reload.brouillon).to include('statut' => 'inconnu')
    end
  end

  describe 'changement de statut ou de type' do
    let(:en_developpement) { '⚙️ en développement' }

    before { integration.update!(statut: en_developpement) }

    def changer(liste, **champs) = patch("/admin/integrations/#{integration.id}", params: { ligne: 1, liste:, integration: champs })
    def statut_sur_la_fiche(solution) = ligne_de_la_fiche(solution).at_css('[name="integration[statut]"] option[selected]')&.text

    it 'garde hors du site l’intégration passée « en production » jusqu’à la publication de la solution' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      expect(response).to have_http_status(:ok)
      expect(flux('message-integrations').text.squish).to eq('« Acheteza (Logiciel métier) → API QF (API) (intégrée) » : brouillon enregistré, non publié.')
      expect(pages_publiques).to eq(hors_ligne)
      expect(statut_sur_la_fiche(acheteza)).to eq(Integration::STATUT_EN_PRODUCTION)

      publier(acheteza)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil)
      expect(pages_publiques).to eq(en_ligne)
    end

    it 'garde hors du site le changement de type jusqu’à la publication de la solution' do
      integration.update!(statut: Integration::STATUT_EN_PRODUCTION)
      changer('integratrices', type_integration: 'expose')
      expect(integration.reload.type_integration).to eq('consomme')
      expect(sections_de_la_solution).to eq(['Données et API utilisées'])

      publier(api_qf)
      expect(integration.reload.type_integration).to eq('expose')
      expect(sections_de_la_solution).to eq(['Données et API fournies'])
    end

    it 'montre sur la fiche de l’autre solution publiée l’intégration telle qu’en ligne, que son abandon ne touche pas' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      expect(statut_sur_la_fiche(api_qf)).to eq(en_developpement)

      abandonner(api_qf)
      expect(integration.reload.brouillon).to include('statut' => Integration::STATUT_EN_PRODUCTION)
      expect(statut_sur_la_fiche(acheteza)).to eq(Integration::STATUT_EN_PRODUCTION)
    end

    it 'garde dans l’historique l’avant et l’après du statut publié' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      publier(acheteza)
      version = integration.versions.last
      expect([version.event, version.changeset['statut']]).to eq(['publication', [en_developpement, Integration::STATUT_EN_PRODUCTION]])
    end

    it 'défait le changement à l’abandon du brouillon de la solution qui le porte' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      abandonner(acheteza)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => en_developpement, 'brouillon' => nil)
      expect(statut_sur_la_fiche(acheteza)).to eq(en_developpement)
    end

    it 'ne laisse rien à publier quand le statut revient à sa valeur en ligne' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      changer('integrees', statut: en_developpement)
      expect(integration.reload.brouillon).to be_nil
    end

    it 'enregistre tout de suite les démarches cochées sur la page de l’intégration, le reste attendant la publication' do
      patch "/admin/integrations/#{integration.id}", params: { integration: { statut: Integration::STATUT_EN_PRODUCTION, demarche_ids: [''] } }
      expect(integration.reload.slice(:statut, :demarche_ids)).to eq('statut' => en_developpement, 'demarche_ids' => [])
      expect(integration.brouillon).to include('statut' => Integration::STATUT_EN_PRODUCTION, 'porteuse_id' => acheteza.id)
      expect(integration.brouillon).not_to have_key('demarche_ids')
    end

    it 'range la ligne dans l’onglet de son type en brouillon sur la fiche qui le porte, nombres et rangement compris' do
      api_qf.update!(visible: false)
      patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { type_integration: 'expose' } }
      fiche(acheteza)
      ligne = "tr##{ActionView::RecordIdentifier.dom_id(integration)}"
      expect(page.at_css("#onglet-api-fournies-panneau #{ligne}")).to be_present
      expect(page.at_css("#onglet-api-integrees-panneau #{ligne}")).to be_nil
      expect(%w[api-fournies api-integrees].map { page.at_css("#onglet-#{it}").text.squish }).to eq(['API/jeu de données fournis (1)', 'API/jeu de données intégrés (0)'])
      expect(page.css("#onglet-api-fournies-panneau #{ligne} button").map { it.text.squish }.grep(/Monter|Descendre/)).to be_empty
    end

    it 'enregistre tout de suite quand les deux solutions sont masquées' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil)
    end

    it 'garde la saisie faite après le masquage de la solution qui portait un changement, sans brouillon à publier' do
      api_qf.update!(visible: false)
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      acheteza.update!(visible: false)
      changer('integrees', statut: '📦 en recette')
      publier(acheteza)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => '📦 en recette', 'brouillon' => nil)
    end

    it 'garde, après le masquage des deux solutions, l’intégration dont le retrait attendait quand on enregistre son statut' do
      retirer
      [acheteza, api_qf].each { it.update!(visible: false) }
      changer('integratrices', statut: '📦 en recette')
      expect(response).to have_http_status(:ok)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => '📦 en recette', 'brouillon' => nil)

      integration.update!(brouillon: { 'retiree' => '1', 'porteuse_id' => acheteza.id })
      patch "/admin/integrations/#{integration.id}", params: { integration: { statut: en_developpement } }
      expect(response).to redirect_to("/admin/integrations/#{integration.id}/edit")
      expect(integration.reload.statut).to eq(en_developpement)
    end

    it 'remet pour de bon, après le masquage des deux solutions, l’intégration dont le retrait attendait' do
      retirer
      [acheteza, api_qf].each { it.update!(visible: false) }
      changer('integrees', retiree: '0')
      publier(acheteza)
      expect(integration.reload.brouillon).to be_nil
    end

    it 'n’enregistre aucune démarche sur la page de l’intégration quand le changement est refusé' do
      autre_demarche = Demarche.create!(nom: 'Bourses').tap { Recommandation.create!(demarche: it, solution: api_qf, niveau: :niveau_1) }
      autre_api = Solution.create!(nom: 'API Impôt', categorie: 'api')
      patch "/admin/integrations/#{integration.id}", params: { integration: { integree_id: autre_api.id, demarche_ids: [demarche.id, autre_demarche.id] } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(integration.reload.demarche_ids).to eq([demarche.id])
    end
  end
end
