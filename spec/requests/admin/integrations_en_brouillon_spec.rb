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
end
