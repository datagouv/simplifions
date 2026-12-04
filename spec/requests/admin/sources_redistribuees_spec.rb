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

  it 'ne propose pas de publier un système d’information source, et refuse sa publication' do
    expect(fiche(si_caf).css('button').map { it.text.squish }).not_to include('Publier')

    patch "/admin/solutions/#{si_caf.id}", params: { solution: { visible: '1' } }

    expect(si_caf.reload).not_to be_visible
    expect(page.text).to include('Un système d’information source ne se publie pas')
  end
end
