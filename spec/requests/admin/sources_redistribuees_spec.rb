require 'rails_helper'

RSpec.describe 'Sources redistribuées par une API' do
  let(:admin) { Admin.create!(email: 'dorine@example.gouv.fr', password: 'mot-de-passe-solide') }
  let!(:quotient_familial) { Solution.create!(nom: 'API Particulier · QF', categorie: 'api', visible: true) }
  let!(:si_caf) { Solution.create!(nom: 'SI CAF', categorie: 'systeme_source') }

  before { sign_in admin }

  def page = response.parsed_body
  def fiche(solution) = get("/admin/solutions/#{solution.id}/edit").then { page }
  def onglets(solution) = fiche(solution).css('.fr-tabs__tab').map { it.text.squish }

  it 'déclare depuis la fiche de l’API la source qu’elle redistribue, que la fiche du SI montre une fois l’API publiée' do
    expect(onglets(quotient_familial)).to include('Sources redistribuées (0)')

    post '/admin/integrations', params: { ligne: 1, liste: 'sources', integration: { integratrice_id: quotient_familial.id, integree_id: si_caf.id } }, as: :turbo_stream

    expect(response).to have_http_status(:ok)
    expect(Integration.redistribue.pluck(:integratrice_id, :integree_id)).to eq([[quotient_familial.id, si_caf.id]])
    expect(onglets(quotient_familial)).to include('Sources redistribuées (1)')
    expect(onglets(si_caf)).to include('API qui la redistribuent (0)')

    patch "/admin/solutions/#{quotient_familial.id}", params: { solution: { visible: '1' } }
    expect(onglets(si_caf)).to include('API qui la redistribuent (1)')
  end

  it 'propose de cocher l’intégration d’une source sous la carte de l’API qui la redistribue, sur la fiche de la démarche' do
    Integration.create!(integratrice: quotient_familial, integree: si_caf, type_integration: 'redistribue')
    api_particulier = Solution.create!(nom: 'API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
    Integration.create!(integratrice: api_particulier, integree: quotient_familial, type_integration: 'expose')
    demarche = Demarche.create!(nom: 'Tarification sociale')
    carte = Recommandation.create!(demarche:, solution: api_particulier, niveau: :niveau_2)
    Recommandation.create!(demarche:, solution: quotient_familial, niveau: :niveau_1)
    cdap = Solution.create!(nom: 'CDAP', categorie: 'site_de_consultation')
    Integration.create!(integratrice: cdap, integree: si_caf, type_integration: 'consomme', statut: '✅ en production')

    get "/admin/demarches/#{demarche.id}/edit"

    fenetre = page.at_css("dialog#fenetre-integrations-#{ActionView::RecordIdentifier.dom_id(carte)}")
    expect(fenetre.css('label').map { it.text.squish }).to include(a_string_starting_with('CDAP (Portail de consultation) → SI CAF'))
    expect(page.at_css('dialog#fenetre-integrations-rattachees-a-aucune-solution')).to be_nil
  end

  it 'ne montre ni statut ni démarches sur la page d’une redistribution, et ne propose « Redistribuée » sur aucune autre' do
    Recommandation.create!(demarche: Demarche.create!(nom: 'Tarification sociale'), solution: si_caf, niveau: :niveau_1)
    redistribution = Integration.create!(integratrice: quotient_familial, integree: si_caf, type_integration: 'redistribue')
    cdap = Solution.create!(nom: 'CDAP', categorie: 'site_de_consultation')
    integration = Integration.create!(integratrice: cdap, integree: si_caf, type_integration: 'consomme')

    get "/admin/integrations/#{redistribution.id}/edit"
    expect(page.at_css('select[name="integration[statut]"]')).to be_nil
    expect(page.at_css('input[name="integration[demarche_ids][]"]')).to be_nil

    get "/admin/integrations/#{integration.id}/edit"
    expect(page.css('select[name="integration[type_integration]"] option').map(&:text)).not_to include('Redistribuée')
    expect(page.css('input[name="integration[demarche_ids][]"][type=checkbox]')).not_to be_empty
  end

  it 'ne propose pas de publier un système d’information source, et refuse sa publication' do
    expect(fiche(si_caf).css('button').map { it.text.squish }).not_to include('Publier')

    patch "/admin/solutions/#{si_caf.id}", params: { solution: { visible: '1' } }

    expect(si_caf.reload).not_to be_visible
    expect(page.text).to include('Un système d’information source ne se publie pas')
  end
end
