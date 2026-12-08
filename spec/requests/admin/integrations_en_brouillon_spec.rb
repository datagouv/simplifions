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
  def ligne_de_la_fiche(solution, cible = integration) = fiche(solution).at_css("tr##{ActionView::RecordIdentifier.dom_id(cible)}")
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
      expect(etat.at_css('.fr-badge--warning').text.squish).to eq('Retirée · à publier')
      expect(etat.css('button').map { it.text.squish }).not_to include('Abandonner le brouillon')
    end

    it 'refuse sur la page de l’intégration un changement de l’intégration retirée, qui se fait depuis la fiche de sa solution' do
      retirer
      get "/admin/integrations/#{integration.id}/edit"
      etat = page.at_css(ETAT_DE_LA_FICHE)
      expect(etat.text.squish).to include('En attente dans le brouillon de Acheteza (Logiciel métier) : elle se modifie depuis sa fiche.')
      expect(etat.at_css("a[href='/admin/solutions/#{acheteza.id}/edit']")).to be_present

      patch "/admin/integrations/#{integration.id}", params: { integration: { statut: '📦 en recette' } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('L’intégration attend dans le brouillon de « Acheteza (Logiciel métier) »')
      expect(integration.reload.brouillon).to include('retiree' => '1')
      expect(integration.brouillon).not_to have_key('statut')
    end

    it 'supprime tout de suite quand les deux solutions sont masquées' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      retirer
      expect(Integration.exists?(integration.id)).to be(false)
    end

    it 'met en brouillon le retrait demandé depuis une page qui n’envoie pas l’onglet de la ligne' do
      delete "/admin/integrations/#{integration.id}", params: { ligne: 1 }
      expect(response).to have_http_status(:ok)
      expect(integration.reload.brouillon).to include('retiree' => '1', 'porteuse_id' => acheteza.id)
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

    it 'montre sur la fiche de l’autre solution publiée l’intégration telle qu’en ligne, en attente et non modifiable, que son abandon ne touche pas' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      ligne = ligne_de_la_fiche(api_qf)
      expect(ligne.text.squish).to include('Acheteza (Logiciel métier)', en_developpement, 'En attente dans le brouillon de Acheteza (Logiciel métier)')
      expect(ligne.at_css('a[href]')['href']).to eq("/admin/solutions/#{acheteza.id}/edit")
      expect(ligne.css('select, button')).to be_empty

      abandonner(api_qf)
      expect(integration.reload.brouillon).to include('statut' => Integration::STATUT_EN_PRODUCTION)
      expect(statut_sur_la_fiche(acheteza)).to eq(Integration::STATUT_EN_PRODUCTION)
    end

    it 'refuse un enregistrement de la ligne depuis la fiche de l’autre solution, ouverte avant le changement, et garde le changement en attente' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      changer('integratrices', integratrice_id: acheteza.id, type_integration: 'consomme', statut: en_developpement)
      expect(response).to have_http_status(:unprocessable_content)
      expect(flux('message-integrations').text.squish).to include('L’intégration attend dans le brouillon de « Acheteza (Logiciel métier) »')
      expect(integration.reload.brouillon).to include('statut' => Integration::STATUT_EN_PRODUCTION, 'porteuse_id' => acheteza.id)
    end

    it 'refuse un retrait depuis la fiche de l’autre solution, ouverte avant le changement' do
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      delete "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices' }
      expect(response).to have_http_status(:unprocessable_content)
      expect(integration.reload.brouillon).to include('statut' => Integration::STATUT_EN_PRODUCTION)
      expect(integration.brouillon).not_to have_key('retiree')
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
      expect(%w[api-fournies api-integrees].map { page.at_css("#onglet-#{it}").text.squish }).to eq(['API/jeu de données fournis (1)', 'API et données intégrées (0)'])
      expect(page.css("#onglet-api-fournies-panneau #{ligne} button").map { it.text.squish }.grep(/Monter|Descendre/)).to be_empty
    end

    it 'enregistre tout de suite quand les deux solutions sont masquées' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      changer('integrees', statut: Integration::STATUT_EN_PRODUCTION)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil)
    end

    it 'laisse corriger sur place la ligne refusée entre deux solutions masquées qui allait vers une solution publiée' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      api_impot = Solution.create!(nom: 'API Impôt', categorie: 'api', visible: true)
      changer('integrees', integree_id: api_impot.id)
      expect(response).to have_http_status(:unprocessable_content)
      expect(integration.reload.slice(:integree_id, :brouillon)).to eq('integree_id' => api_qf.id, 'brouillon' => nil)
      expect(ligne_rendue_sur_place.text).not_to include('En attente dans le brouillon')
      expect(ligne_rendue_sur_place.css('select')).not_to be_empty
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
      changer('integrees', statut: '📦 en recette')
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

  describe 'ligne ajoutée' do
    let!(:bouquet) do
      Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', slug: 'bouquet', visible: true)
        .tap { Integration.create!(integratrice: it, integree: api_qf, type_integration: 'expose') }
    end
    let!(:zeta) { Solution.create!(nom: 'Zeta', categorie: 'logiciel_metier_cle_en_main', slug: 'zeta', visible: true) }
    let!(:api_impot) { Solution.create!(nom: 'API Impôt', categorie: 'api', visible: true, uid_datagouv: 'impot1') }

    def ajouter(liste, **champs) = post('/admin/integrations', params: { ligne: 1, liste:, integration: champs }).then { Integration.last }
    def page_publique(slug) = get("/solutions/#{slug}").then { response.body }
    def fenetre_des_demarches = Nokogiri::HTML5.fragment(response.body).css('turbo-stream[target=formulaires-integrations] template').map { Nokogiri::HTML5.fragment(it.inner_html) }.filter_map { it.at_css('dialog') }.first

    def onglet(solution, cle) = fiche(solution).at_css("#onglet-#{cle}").text.squish

    it 'garde hors du site la ligne ajoutée, « Ajoutée au brouillon » sur la fiche de sa solution seulement, jusqu’à la publication' do
      ajoutee = ajouter('integrees', integratrice_id: acheteza.id, integree_id: api_impot.id, statut: Integration::STATUT_EN_PRODUCTION)
      expect(flux('message-integrations').text.squish).to eq('« Acheteza (Logiciel métier) → API Impôt (API) (intégrée) » : brouillon enregistré, non publié.')
      expect(ligne_de_la_fiche(acheteza, ajoutee).at_css('p.fr-badge').text.squish).to eq('Ajoutée au brouillon')
      expect(onglet(acheteza, 'api-integrees')).to eq('API et données intégrées (2)')
      expect(ligne_de_la_fiche(api_impot, ajoutee)).to be_nil
      expect(onglet(api_impot, 'integratrices')).to eq('Solutions qui l’intègrent (0)')
      expect(page_publique('acheteza')).not_to include('dataservices/impot1')

      publier(acheteza)
      expect(ajoutee.reload.brouillon).to be_nil
      expect(ajoutee.versions.last.event).to eq('publication')
      expect(page_publique('acheteza')).to include('dataservices/impot1')
      expect(ligne_de_la_fiche(api_impot, ajoutee)).to be_present
    end

    it 'ne marque pas « Ajoutée au brouillon » une ligne refusée' do
      ajouter('integrees', integratrice_id: acheteza.id, integree_id: '')
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).not_to include('Ajoutée au brouillon')
    end

    it 'ne fait pas paraître « Comparer » sur la page d’une solution intégratrice avant la publication de l’API fournie ajoutée' do
      bourses = Demarche.create!(nom: 'Bourses', slug: 'bourses', visible: true)
      api_dgfip = Solution.create!(nom: 'API DGFiP', categorie: 'api', visible: true, uid_datagouv: 'dgfip1')
      Recommandation.create!(demarche: bourses, solution: api_dgfip, niveau: :niveau_1, visible: true)
      bouquet.organisations << Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')
      Recommandation.create!(demarche: bourses, solution: bouquet, niveau: :niveau_2, visible: true)
      Integration.create!(integratrice: zeta, integree: api_dgfip, type_integration: 'consomme', statut: Integration::STATUT_EN_PRODUCTION, demarches: [bourses])
      ajouter('fournies', integratrice_id: bouquet.id, integree_id: api_dgfip.id)
      expect(page_publique('zeta')).not_to include('Comparer avec les autres solutions')

      publier(bouquet)
      expect(page_publique('zeta')).to include('Comparer avec les autres solutions')
    end

    it 'laisse hors des intégrations des API d’un bouquet la ligne ajoutée au brouillon d’une autre solution' do
      ajouter('integrees', integratrice_id: zeta.id, integree_id: api_qf.id, statut: Integration::STATUT_EN_PRODUCTION)
      via = fiche(bouquet).at_css('#onglet-integratrices-panneau').css('li').map { it.text.squish }
      expect(via).to eq(['Acheteza (Logiciel métier) — via API QF (API) Voir la fiche'])
    end

    it 'laisse hors des solutions qu’une solution intègre l’API fournie ajoutée au brouillon d’une autre solution' do
      ajouter('fournies', integratrice_id: zeta.id, integree_id: api_qf.id)
      expect(onglet(acheteza, 'solutions-integrees')).to eq('Solutions qu’elle intègre (1)')
      expect(page.at_css('#onglet-solutions-integrees-panneau ul').text).to include('Bouquet')
      expect(page.at_css('#onglet-solutions-integrees-panneau ul').text).not_to include('Zeta')
    end

    it 'garde la ligne ajoutée hors des API fournies et des solutions intégratrices sur le site' do
      fournie = ajouter('fournies', integratrice_id: bouquet.id, integree_id: api_impot.id)
      expect(fiche(bouquet).at_css("#onglet-api-fournies-panneau tr##{ActionView::RecordIdentifier.dom_id(fournie)} p.fr-badge").text.squish).to eq('Ajoutée au brouillon')
      ajouter('integrees', integratrice_id: zeta.id, integree_id: api_qf.id, statut: Integration::STATUT_EN_PRODUCTION)
      expect(page_publique('bouquet')).to include('Acheteza')
      expect(page_publique('bouquet')).not_to include('dataservices/impot1', 'Zeta')

      [bouquet, zeta].each { publier(it) }
      expect(page_publique('bouquet')).to include('dataservices/impot1', 'Zeta')
    end

    it 'ouvre après l’ajout une fenêtre pour ajouter l’intégration aux démarches qui recommandent l’API, rien de coché, en tête et signalées celles où la solution figure' do
      api_cantine = Solution.create!(nom: 'API Cantine', categorie: 'api', visible: true)
      cantine = Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)
      [demarche, cantine].each { Recommandation.create!(demarche: it, solution: api_cantine, niveau: :niveau_2, visible: true) }
      ajoutee = ajouter('integrees', integratrice_id: acheteza.id, integree_id: api_cantine.id, statut: Integration::STATUT_EN_PRODUCTION)

      fenetre = fenetre_des_demarches
      cases = fenetre.css('input[type=checkbox]').map { [fenetre.at_css("label[for='#{it['id']}']").text.squish, it['checked'].present?] }
      expect([fenetre.at_css('h2').text.squish, cases]).to eq(['Cocher l’intégration dans les démarches', [['Aides Solution déjà référencée ici', false], ['Cantine', false]]])
      expect(fenetre.css('button[type=submit]').map { it.text.squish }).to eq(['Ajouter ces intégrations aux démarches sélectionnées'])

      patch "/admin/integrations/#{ajoutee.id}", params: { ligne: 1, liste: 'integrees', fiche: acheteza.id, integration: { demarche_ids: ['', demarche.id, cantine.id] } }
      expect(ajoutee.reload.demarche_ids).to contain_exactly(demarche.id, cantine.id)
    end

    it 'refuse, sans fenêtre, l’API qu’une ligne de la fiche intègre déjà dans le brouillon' do
      ligne = Integration.create!(integratrice: zeta, integree: api_qf, type_integration: 'consomme')
      patch "/admin/integrations/#{ligne.id}", params: { ligne: 1, liste: 'integrees', fiche: zeta.id, integration: { integree_id: api_impot.id } }
      expect(ligne.reload.brouillon['integree_id']).to eq(api_impot.id.to_s)

      expect { ajouter('integrees', integratrice_id: zeta.id, integree_id: api_impot.id) }.not_to change(Integration, :count)
      expect(flux('message-integrations').text.squish).to include('Déjà dans la liste')
      expect(fenetre_des_demarches).to be_nil
    end

    it 'rouvre la fenêtre depuis chaque ligne : « Ajouter aux démarches » sans démarche cochée, sinon « Démarches (N) »' do
      ligne = Integration.create!(integratrice: zeta, integree: api_qf, type_integration: 'consomme')
      bouton = ->(solution, cible) { ligne_de_la_fiche(solution, cible).css('a').find { it.text.include?('démarches') } }
      expect(bouton.call(zeta, ligne).text.squish).to start_with('Ajouter aux démarches ')

      lien = bouton.call(acheteza, integration)
      expect([lien.text.squish, lien['title']]).to eq(['Démarches (1) : modifier les intégrations aux démarches de l’intégration Acheteza (Logiciel métier) → API QF (API) (intégrée)', 'Modifier les intégrations aux démarches (1)'])
      get lien['href'], headers: { 'Accept' => 'text/vnd.turbo-stream.html' }
      cases = fenetre_des_demarches.css('input[type=checkbox]').map { [it.parent.at_css('label').text.squish, it['checked'].present?] }
      expect(cases).to eq([['Aides Solution déjà référencée ici', true]])
    end

    it 'remplace le bouton des démarches par un message sur une ligne dont l’API change dans le brouillon, où l’enregistrement serait refusé' do
      Recommandation.create!(demarche:, solution: api_impot, niveau: :niveau_2, visible: true)
      ligne = Integration.create!(integratrice: zeta, integree: api_qf, type_integration: 'consomme')
      patch "/admin/integrations/#{ligne.id}", params: { ligne: 1, liste: 'integrees', fiche: zeta.id, integration: { integree_id: api_impot.id } }

      rendue = ligne_de_la_fiche(zeta, ligne)
      expect([rendue.css('a').map { it.text.squish }.grep(/démarches/), rendue.at_css('.fr-hint-text').text.squish]).to eq([[], 'Démarches : à cocher une fois le changement d’API publié.'])
    end

    it 'mène à la page de l’intégration depuis « Démarches » sans JavaScript' do
      get "/admin/integrations/#{integration.id}/demarches", params: { liste: 'integrees', fiche: acheteza.id }
      expect(response).to redirect_to("/admin/integrations/#{integration.id}/edit")
    end

    it 'dit sur la ligne qu’aucune démarche ne recommande son API' do
      ligne = Integration.create!(integratrice: zeta, integree: api_impot, type_integration: 'consomme')
      expect(ligne_de_la_fiche(zeta, ligne).at_css('.fr-hint-text').text.squish).to eq('Aucune démarche ne recommande l’API.')
    end

    it 'n’ouvre pas de fenêtre de démarches quand aucune ne recommande l’API ajoutée' do
      ajouter('integrees', integratrice_id: zeta.id, integree_id: api_impot.id)
      expect(fenetre_des_demarches).to be_nil
    end

    it 'garde hors de la couverture de la démarche la ligne ajoutée depuis la page des intégrations, ses démarches cochées tout de suite' do
      post '/admin/integrations', params: { integration: { integratrice_id: zeta.id, integree_id: api_qf.id, type_integration: 'consomme', statut: Integration::STATUT_EN_PRODUCTION, demarche_ids: [demarche.id] } }
      ajoutee = Integration.last
      expect(ajoutee.demarche_ids).to eq([demarche.id])
      expect(get('/demarches/aides').then { page.css('.reco-card').text }).not_to include('Zeta')

      publier(zeta)
      expect(get('/demarches/aides').then { page.css('.reco-card').text }).to include('Zeta')
    end

    it 'marque « Ajoutée au brouillon » sur la carte de la démarche la ligne ajoutée au brouillon d’une solution' do
      post '/admin/integrations', params: { integration: { integratrice_id: zeta.id, integree_id: api_qf.id, type_integration: 'consomme', statut: Integration::STATUT_EN_PRODUCTION, demarche_ids: [demarche.id] } }
      integrations_de_la_carte = -> { get("/admin/demarches/#{demarche.id}/edit").then { page.css('.integratrices-par-categorie li').map { it.text.squish } } }
      expect(integrations_de_la_carte.call).to eq(['Logiciel métier (2) : Acheteza, Zeta Ajoutée au brouillon'])

      publier(zeta)
      expect(integrations_de_la_carte.call).to eq(['Logiciel métier (2) : Acheteza, Zeta'])
    end

    it 'garde hors du site les changements de la ligne ajoutée' do
      ajoutee = ajouter('integrees', integratrice_id: acheteza.id, integree_id: api_impot.id)
      patch "/admin/integrations/#{ajoutee.id}", params: { ligne: 1, liste: 'integrees', integration: { statut: Integration::STATUT_EN_PRODUCTION } }
      expect(ajoutee.reload.statut).to eq(Integration::STATUT_EN_PRODUCTION)
      expect(ligne_de_la_fiche(acheteza, ajoutee).at_css('p.fr-badge').text.squish).to eq('Ajoutée au brouillon')
      expect(page_publique('acheteza')).not_to include('dataservices/impot1')
    end

    it 'supprime la ligne ajoutée à l’abandon du brouillon de sa solution, et tout de suite quand on la retire' do
      ajoutee = ajouter('integrees', integratrice_id: acheteza.id, integree_id: api_impot.id)
      abandonner(acheteza)
      expect(Integration.exists?(ajoutee.id)).to be(false)

      ajoutee = ajouter('integrees', integratrice_id: acheteza.id, integree_id: api_impot.id)
      delete "/admin/integrations/#{ajoutee.id}", params: { ligne: 1, liste: 'integrees' }
      expect(Integration.exists?(ajoutee.id)).to be(false)
    end

    it 'enregistre tout de suite la ligne ajoutée entre deux solutions masquées' do
      [acheteza, api_impot].each { it.update!(visible: false) }
      ajoutee = ajouter('integrees', integratrice_id: acheteza.id, integree_id: api_impot.id)
      expect(ajoutee.brouillon).to be_nil
    end
  end

  describe 'changement depuis la fiche de la solution masquée, l’autre publiée' do
    before { api_qf.update!(visible: false) }

    def badge_sur_la_fiche(solution) = ligne_de_la_fiche(solution).at_css('p.fr-badge')&.text&.squish

    it 'met le retrait dans le brouillon de la solution publiée, dont la fiche le montre et l’abandon le défait' do
      delete "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices' }
      expect(integration.reload.brouillon).to include('retiree' => '1', 'porteuse_id' => acheteza.id)
      expect(badge_sur_la_fiche(acheteza)).to eq('Retirée · à publier')

      abandonner(api_qf)
      expect(integration.reload.brouillon).to be_present
      abandonner(acheteza)
      expect(integration.reload.brouillon).to be_nil
      expect(badge_sur_la_fiche(acheteza)).to be_nil
    end

    it 'montre la ligne retirée depuis la fiche masquée telle qu’en ligne, en attente dans le brouillon de la solution publiée, sur place et au rechargement' do
      delete "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices' }
      sur_place = ligne_rendue_sur_place
      expect(sur_place.text.squish).to include('En attente dans le brouillon de Acheteza (Logiciel métier)')
      expect(sur_place.css('[autofocus]').map { it.text.squish }).to eq(['En attente dans le brouillon de Acheteza (Logiciel métier)'])
      expect(sur_place.css('select, button, s')).to be_empty

      ligne = ligne_de_la_fiche(api_qf)
      expect(ligne.text.squish).to include('En attente dans le brouillon de Acheteza (Logiciel métier)')
      expect(ligne.css('select, button, s')).to be_empty
    end

    it 'met le changement de statut dans le brouillon de la solution publiée' do
      patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { statut: '⚙️ en développement' } }
      expect(ligne_rendue_sur_place.css('[autofocus]').map { it.text.squish }).to eq(['En attente dans le brouillon de Acheteza (Logiciel métier)'])
      expect(integration.reload.statut).to eq(Integration::STATUT_EN_PRODUCTION)
      expect(integration.brouillon).to include('statut' => '⚙️ en développement', 'porteuse_id' => acheteza.id)

      publier(acheteza)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => '⚙️ en développement', 'brouillon' => nil)
    end

    describe 'ligne vers une solution publiée' do
      let!(:zeta) { Solution.create!(nom: 'Zeta', categorie: 'logiciel_metier_cle_en_main', slug: 'zeta', visible: true) }

      def dans_la_reponse?(cible) = response.body.include?("id=\"#{ActionView::RecordIdentifier.dom_id(cible)}\"")
      def message = flux('message-integrations').text.squish
      def confirmation_de_suppression(solution) = ligne_de_la_fiche(solution).at_css('button[data-turbo-confirm]')['data-turbo-confirm']

      def envoyer_depuis_la_fiche(solution, formulaire, champs = {})
        form = fiche(solution).at_css("form##{formulaire}_#{ActionView::RecordIdentifier.dom_id(integration)}")
        send(form.at_css('input[name=_method]')['value'], form['action'], params: form.css('input[type=hidden]').to_h { [it['name'], it['value']] }.merge(champs), as: :turbo_stream)
      end

      it 'montre la ligne ajoutée depuis la fiche masquée sur la fiche de la solution publiée seulement, sur place comme au rechargement' do
        post '/admin/integrations', params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, integree_id: api_qf.id, type_integration: 'consomme' } }
        ajoutee = Integration.last
        expect(ajoutee.brouillon).to include('ajoutee' => '1', 'porteuse_id' => zeta.id)
        expect(dans_la_reponse?(ajoutee)).to be(false)
        expect(message).to eq('« Zeta (Logiciel métier) → API QF (API) (intégrée) » : en attente dans le brouillon de Zeta (Logiciel métier), sur sa fiche.')
        expect(flux('onglet-integratrices').text.squish).to eq('Solutions qui l’intègrent (1)')

        expect(ligne_de_la_fiche(api_qf, ajoutee)).to be_nil
        expect(ligne_de_la_fiche(zeta, ajoutee).at_css('p.fr-badge').text.squish).to eq('Ajoutée au brouillon')
      end

      it 'garde sur la fiche masquée, en attente dans le brouillon de la solution publiée, la ligne entre deux solutions masquées dont l’autre côté devient celle-ci' do
        acheteza.update!(visible: false)
        patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, type_integration: 'consomme' } }
        expect(integration.reload.integratrice).to eq(acheteza)
        expect(integration.brouillon).to include('integratrice_id' => zeta.id.to_s, 'porteuse_id' => zeta.id)
        expect(integration.brouillon).not_to have_key('ajoutee')
        expect(ligne_rendue_sur_place.text.squish).to include('En attente dans le brouillon de Zeta (Logiciel métier)')
        expect(ligne_de_la_fiche(api_qf).text.squish).to include('En attente dans le brouillon de Zeta (Logiciel métier)')

        sur_zeta = ligne_de_la_fiche(zeta)
        expect(sur_zeta.at_css('p.fr-badge').text.squish).to eq('Ajoutée au brouillon')
        expect(sur_zeta.css('select')).not_to be_empty
        expect(sur_zeta.css('[title^=Monter]')).to be_empty
        expect(confirmation_de_suppression(zeta)).not_to include(I18n.t('admin.suppression.immediate'))
      end

      it 'enregistre et retire dans le brouillon, depuis la fiche de la solution publiée qui la porte, la ligne entre deux solutions masquées, que l’abandon rend' do
        acheteza.update!(visible: false)
        patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, type_integration: 'consomme' } }

        envoyer_depuis_la_fiche(zeta, 'formulaire', 'integration[statut]' => '📦 en recette')
        expect(response).to have_http_status(:ok)
        expect(integration.reload.statut).to eq(Integration::STATUT_EN_PRODUCTION)
        expect(integration.brouillon).to include('statut' => '📦 en recette', 'porteuse_id' => zeta.id)
        expect(flux('onglet-api-integrees').text.squish).to eq('API et données intégrées (1)')

        envoyer_depuis_la_fiche(zeta, 'suppression')
        expect(response).to have_http_status(:ok)
        expect(integration.reload.brouillon).to include('retiree' => '1', 'porteuse_id' => zeta.id)

        abandonner(zeta)
        expect(integration.reload.slice(:integratrice_id, :statut, :brouillon)).to eq('integratrice_id' => acheteza.id, 'statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil)
        expect(integration.demarche_ids).to eq([demarche.id])
      end

      it 'garde dans le brouillon de la solution publiée qui la porte la ligne dont un côté en base est publié ensuite' do
        acheteza.update!(visible: false)
        patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, type_integration: 'consomme' } }
        api_qf.update!(visible: true)
        envoyer_depuis_la_fiche(zeta, 'formulaire', 'integration[statut]' => '📦 en recette')
        expect(response).to have_http_status(:ok)
        expect(integration.reload.brouillon).to include('statut' => '📦 en recette', 'porteuse_id' => zeta.id)
      end

      it 'rend la ligne aux solutions masquées quand la solution publiée qui portait ses nouveaux côtés est supprimée' do
        acheteza.update!(visible: false)
        patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, type_integration: 'consomme' } }
        delete "/admin/solutions/#{zeta.id}"
        expect(integration.reload.slice(:integratrice_id, :brouillon)).to eq('integratrice_id' => acheteza.id, 'brouillon' => nil)
        expect(fiche(api_qf).at_css("tr##{ActionView::RecordIdentifier.dom_id(integration)} select")).to be_present
      end
    end
  end

  describe 'masquage de la solution qui porte le changement' do
    let(:en_recette) { '📦 en recette' }

    def changer_le_statut = patch("/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integrees', integration: { statut: en_recette } })
    def masquer(solution) = patch("/admin/solutions/#{solution.id}", params: { solution: { visible: '0' } })

    it 'confie le changement au brouillon de l’autre solution publiée, qui le publie ou l’abandonne' do
      changer_le_statut
      masquer(acheteza)
      expect(acheteza.reload.visible).to be(false)
      expect(integration.reload.slice(:statut, :brouillon)).to include('statut' => Integration::STATUT_EN_PRODUCTION)
      expect(integration.brouillon).to include('statut' => en_recette, 'porteuse_id' => api_qf.id)
      expect(fiche(api_qf).at_css(ETAT_DE_LA_FICHE).css('button').map { it.text.squish }).to include('Publier le brouillon', 'Abandonner le brouillon')

      publier(api_qf)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => en_recette, 'brouillon' => nil)
    end

    it 'confie le retrait en attente à l’autre solution publiée, dont l’abandon remet l’intégration' do
      retirer
      masquer(acheteza)
      expect(integration.reload.brouillon).to include('retiree' => '1', 'porteuse_id' => api_qf.id)

      abandonner(api_qf)
      expect(integration.reload.brouillon).to be_nil
    end

    it 'écrit tout de suite le changement quand l’autre solution est masquée aussi' do
      api_qf.update!(visible: false)
      changer_le_statut
      masquer(acheteza)
      expect(integration.reload.slice(:statut, :brouillon)).to eq('statut' => en_recette, 'brouillon' => nil)
    end

    it 'supprime tout de suite l’intégration retirée quand l’autre solution est masquée aussi' do
      api_qf.update!(visible: false)
      retirer
      masquer(acheteza)
      expect(Integration.exists?(integration.id)).to be(false)
    end

    it 'ne note pas de publication dans l’historique de la ligne ajoutée qui passe au brouillon de l’autre solution' do
      zeta = Solution.create!(nom: 'Zeta', categorie: 'logiciel_metier_cle_en_main', slug: 'zeta', visible: true)
      post '/admin/integrations', params: { ligne: 1, liste: 'integrees', integration: { integratrice_id: zeta.id, integree_id: api_qf.id } }
      ajoutee = Integration.last
      masquer(zeta)
      expect(ajoutee.reload.brouillon).to include('ajoutee' => '1', 'porteuse_id' => api_qf.id)
      expect(ajoutee.versions.map(&:event)).not_to include('publication')
      get "/admin/historique/integrations/#{ajoutee.id}"
      expect(response).to have_http_status(:ok)
    end

    it 'laisse la solution publiée quand le changement à écrire n’est plus valide' do
      api_qf.update!(visible: false)
      integration.update!(brouillon: { 'statut' => 'inconnu', 'porteuse_id' => acheteza.id })
      masquer(acheteza)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('ne peut pas être publiée : Statut de l’intégration doit être choisi dans la liste')
      expect(acheteza.reload.visible).to be(true)
      expect(integration.reload.brouillon).to include('statut' => 'inconnu', 'porteuse_id' => acheteza.id)
    end

    it 'garde l’API fournie telle quelle, ses nouveaux côtés confiés à la solution publiée que lui donne le brouillon, une fois ses deux solutions masquées, jusqu’à sa publication' do
      alpha, zeta = %w[alpha zeta].map { Solution.create!(nom: it.capitalize, categorie: 'brique_logicielle', slug: it, visible: true) }
      fournie = Integration.create!(integratrice: alpha, integree: api_qf, type_integration: 'expose')
      patch "/admin/integrations/#{fournie.id}", params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, type_integration: 'expose' } }
      expect(fournie.reload.brouillon).to include('integratrice_id' => zeta.id.to_s, 'porteuse_id' => api_qf.id)

      [alpha, api_qf].each { masquer(it) }
      expect([alpha, api_qf].map { it.reload.visible }).to eq([false, false])
      expect(fournie.reload.integratrice).to eq(alpha)
      expect(fournie.brouillon).to include('integratrice_id' => zeta.id.to_s, 'porteuse_id' => zeta.id)
      expect(fournie.brouillon).not_to have_key('ajoutee')
      expect(get('/solutions/zeta').then { response.body }).not_to include('Acheteza')
      expect(fiche(zeta).at_css("#onglet-api-fournies-panneau tr##{ActionView::RecordIdentifier.dom_id(fournie)} p.fr-badge").text.squish).to eq('Ajoutée au brouillon')

      get "/admin/historique/integrations/#{fournie.id}"
      expect(response).to have_http_status(:ok)

      publier(zeta)
      expect(fournie.reload.slice(:integratrice_id, :brouillon)).to eq('integratrice_id' => zeta.id, 'brouillon' => nil)
      expect(get('/solutions/zeta').then { response.body }).to include('Acheteza')
    end

    it 'rend à l’abandon l’intégration dont le brouillon change un côté, confiée à la solution publiée qu’il vise une fois ses deux solutions masquées' do
      zeta = Solution.create!(nom: 'Zeta', categorie: 'logiciel_metier_cle_en_main', slug: 'zeta', visible: true)
      patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integratrices', integration: { integratrice_id: zeta.id, type_integration: 'consomme' } }
      expect(integration.reload.brouillon).to include('integratrice_id' => zeta.id.to_s, 'porteuse_id' => api_qf.id)

      [acheteza, api_qf].each { masquer(it) }
      expect(integration.reload.integratrice).to eq(acheteza)
      expect(integration.brouillon).to include('integratrice_id' => zeta.id.to_s, 'porteuse_id' => zeta.id)

      abandonner(zeta)
      expect(integration.reload.slice(:integratrice_id, :integree_id, :statut, :brouillon))
        .to eq('integratrice_id' => acheteza.id, 'integree_id' => api_qf.id, 'statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil)
      expect(integration.demarche_ids).to eq([demarche.id])
    end
  end

  describe 'changement de solution d’une intégration' do
    let!(:api_impot) { Solution.create!(nom: 'API Impôt', categorie: 'api', visible: true) }
    let!(:zeta) { Solution.create!(nom: 'Zeta', categorie: 'logiciel_metier_cle_en_main', slug: 'zeta', visible: true) }

    def changer_sur_la_page(**champs) = patch("/admin/integrations/#{integration.id}", params: { integration: champs })

    it 'ouvre la fiche qui porte le brouillon d’une intégration dont l’API change' do
      integration.update!(demarches: [])
      acheteza.update!(visible: false)
      patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integrees', integration: { integree_id: api_impot.id } }
      expect(integration.reload.brouillon).to include('integree_id' => api_impot.id.to_s, 'porteuse_id' => api_qf.id)

      get "/admin/solutions/#{api_qf.id}/edit"
      expect(response).to have_http_status(:ok)
      expect(fiche(api_qf).at_css(ETAT_DE_LA_FICHE).css('button').map { it.text.squish }).to include('Publier le brouillon')
    end

    it 'confie la ligne ajoutée à la nouvelle solution quand sa solution change sur la page de l’intégration' do
      ajoutee = Integration.new(integratrice: acheteza, integree: api_impot, type_integration: 'consomme').tap { it.ajouter(fiche: acheteza) }
      patch "/admin/integrations/#{ajoutee.id}", params: { integration: { integratrice_id: zeta.id } }
      expect(ajoutee.reload.integratrice).to eq(zeta)
      expect(ajoutee.brouillon).to include('ajoutee' => '1', 'porteuse_id' => zeta.id)
    end

    it 'garde la ligne ajoutée dans le brouillon de sa solution quand son statut change sur la page de l’intégration' do
      ajoutee = Integration.new(integratrice: zeta, integree: api_qf, type_integration: 'consomme').tap { it.ajouter(fiche: api_qf) }
      expect(ajoutee.brouillon).to include('porteuse_id' => api_qf.id)
      patch "/admin/integrations/#{ajoutee.id}", params: { integration: { statut: Integration::STATUT_EN_PRODUCTION } }
      expect(ajoutee.reload.statut).to eq(Integration::STATUT_EN_PRODUCTION)
      expect(ajoutee.brouillon).to include('ajoutee' => '1', 'porteuse_id' => api_qf.id)
    end

    it 'garde telle quelle l’intégration entre deux solutions masquées dont un côté devient publié, ses nouveaux côtés dans le brouillon de celui-ci, que son abandon rend' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      changer_sur_la_page(integratrice_id: zeta.id)
      expect(integration.reload.integratrice).to eq(acheteza)
      expect(integration.brouillon).to include('integratrice_id' => zeta.id.to_s, 'porteuse_id' => zeta.id)
      expect(integration.brouillon).not_to have_key('ajoutee')

      changer_sur_la_page(statut: '📦 en recette', demarche_ids: [''])
      expect(response).to have_http_status(:unprocessable_content)
      expect(integration.reload.demarche_ids).to eq([demarche.id])

      abandonner(zeta)
      expect(integration.reload.slice(:integratrice_id, :statut, :brouillon)).to eq('integratrice_id' => acheteza.id, 'statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil)
      expect(integration.demarche_ids).to eq([demarche.id])
    end

    it 'abandonne le brouillon qui vise une solution supprimée, la publication de celle qui le porte restant possible' do
      integration.update!(demarches: [])
      [acheteza, api_qf].each { it.update!(visible: false) }
      api_b = Solution.create!(nom: 'API B', categorie: 'api')
      changer_sur_la_page(integratrice_id: zeta.id, integree_id: api_b.id)
      expect(integration.reload.brouillon).to include('integree_id' => api_b.id.to_s, 'porteuse_id' => zeta.id)

      delete "/admin/solutions/#{api_b.id}"
      expect(integration.reload.slice(:integree_id, :brouillon)).to eq('integree_id' => api_qf.id, 'brouillon' => nil)
      publier(zeta)
      expect(zeta.reload.visible).to be(true)
    end

    it 'écrit à la publication de la solution qui les porte les nouveaux côtés d’une intégration entre deux solutions masquées' do
      [acheteza, api_qf].each { it.update!(visible: false) }
      changer_sur_la_page(integratrice_id: zeta.id)

      publier(zeta)
      expect(integration.reload.slice(:integratrice_id, :brouillon)).to eq('integratrice_id' => zeta.id, 'brouillon' => nil)
    end
  end

  describe 'rang des API fournies' do
    let!(:api_w) { Solution.create!(nom: 'API W', categorie: 'api', visible: true) }
    let!(:api_x) { Solution.create!(nom: 'API X', categorie: 'api') }
    let!(:api_y) { Solution.create!(nom: 'API Y', categorie: 'api', visible: true) }
    let!(:fournies) { [api_w, api_x, api_y].map.with_index(1) { |api, ordre| Integration.create!(integratrice: acheteza, integree: api, type_integration: 'expose', ordre:) } }

    it 'laisse à son rang, sans badge, l’API fournie que le brouillon de sa solution donne à une autre' do
      autre = Solution.create!(nom: 'Autre', categorie: 'brique_logicielle', slug: 'autre', visible: true)
      w, = fournies
      patch "/admin/integrations/#{w.id}", params: { integration: { integratrice_id: autre.id } }
      expect(w.reload.brouillon).to include('integratrice_id' => autre.id.to_s, 'porteuse_id' => acheteza.id)

      ligne = ligne_de_la_fiche(acheteza, w)
      expect(ligne.at_css('p.fr-badge')).to be_nil
      expect(ligne.css('[title^=Monter]')).not_to be_empty
    end

    it 'range seulement les API que l’onglet montre quand une API fournie passe en intégrée dans le brouillon' do
      w, x, y = fournies
      patch "/admin/integrations/#{x.id}", params: { integration: { type_integration: 'consomme' } }
      expect(x.reload.brouillon).to include('type_integration' => 'consomme', 'porteuse_id' => acheteza.id)

      patch "/admin/integrations/#{y.id}/position", params: { sens: 'monter' }, as: :turbo_stream
      expect(response).to have_http_status(:ok)
      expect([w, x, y].map { it.reload.ordre }).to eq([2, 2, 1])

      patch "/admin/integrations/#{x.id}/position", params: { sens: 'monter' }, as: :turbo_stream
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe 'brouillon de la solution qui porte un changement d’intégration' do
    include ActiveSupport::Testing::TimeHelpers

    let(:immediate) { I18n.t('admin.suppression.immediate') }

    def boutons_du_panneau = Nokogiri::HTML5.fragment(flux('brouillon-de-la-fiche').at_css('template').inner_html).css('button').map { it.text.squish }
    def confirmation_de_suppression(solution, ligne) = fiche(solution).at_css("tr##{ActionView::RecordIdentifier.dom_id(ligne)} button[data-turbo-confirm]")['data-turbo-confirm']

    it 'compte la solution en brouillon dans la liste, son filtre et l’accueil, datée par le changement' do
      travel_to(Time.zone.local(2026, 11, 20, 10)) { retirer }

      get '/admin/solutions', params: { etat: 'brouillons' }
      expect(page.css('.liste-defilante a').map { [it.at_css('.fr-text--bold').text.strip, it.css('.fr-badge').map(&:text).join(' ')] })
        .to eq([['Acheteza', 'Publiée Brouillon']])

      get '/admin'
      brouillons = page.at_css('section[aria-labelledby=a-reprendre]').css('li').map { |brouillon| brouillon.css('p').map { it.text.squish } }
      expect(brouillons).to eq([['Solution · brouillon du 20/11/2026', 'Acheteza (Logiciel métier)', '1 intégration à publier']])
    end

    it 'met à jour sur place le panneau « État et actions » de la fiche après une ligne enregistrée' do
      retirer
      expect(boutons_du_panneau).to include('Publier le brouillon', 'Abandonner le brouillon')

      patch "/admin/integrations/#{integration.id}", params: { ligne: 1, liste: 'integrees', integration: { retiree: '0' } }
      expect(boutons_du_panneau).not_to include('Publier le brouillon', 'Abandonner le brouillon')
    end

    it 'propose sur sa fiche de publier ou d’abandonner le brouillon, depuis la date du changement' do
      travel_to(Time.zone.local(2026, 11, 20, 10)) { retirer }

      etat = fiche(acheteza).at_css(ETAT_DE_LA_FICHE)
      expect(etat.at_css('section[aria-label=Brouillon]').text.squish).to include('depuis le 20/11/2026')
      expect(etat.css('button').map { it.text.squish }).to include('Publier le brouillon', 'Abandonner le brouillon')
      expect(fiche(api_qf).at_css(ETAT_DE_LA_FICHE).css('button').map { it.text.squish }).not_to include('Abandonner le brouillon')
    end

    it 'dit au-dessus des lignes d’une solution publiée que le changement attend sa publication' do
      fiche(acheteza)
      expect(page.at_css('#onglet-api-integrees-panneau p').text.squish)
        .to eq('Solution publiée : un changement de ligne attend « Publier le brouillon » ; « Abandonner le brouillon » le défait.')
    end

    it 'dit au-dessus des lignes d’une solution masquée qu’une ligne vers une solution publiée attend sa publication' do
      api_qf.update!(visible: false)
      fiche(api_qf)
      expect(page.at_css('#onglet-integratrices-panneau p').text.squish)
        .to eq('Solution masquée : « Enregistrer » met en ligne tout de suite, sauf une ligne vers une solution publiée, qui attend la publication de celle-ci.')
    end

    it 'n’annonce de suppression immédiate que sur une ligne ajoutée au brouillon' do
      expect(confirmation_de_suppression(acheteza, integration)).to eq('Supprimer l’intégration Acheteza (Logiciel métier) → API QF (API) (intégrée) ?')
      get "/admin/integrations/#{integration.id}/edit"
      expect(page.at_css('form[data-turbo-confirm]')['data-turbo-confirm']).to eq('Supprimer « Acheteza (Logiciel métier) → API QF (API) (intégrée) » ?')

      post '/admin/integrations', params: { ligne: 1, liste: 'integrees', integration: { integratrice_id: acheteza.id, integree_id: Solution.create!(nom: 'API Impôt', categorie: 'api').id } }
      expect(confirmation_de_suppression(acheteza, Integration.last)).to eq("Supprimer l’intégration Acheteza (Logiciel métier) → API Impôt (API) (intégrée) ? #{immediate}")
    end
  end
end
