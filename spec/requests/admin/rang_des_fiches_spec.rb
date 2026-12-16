require 'rails_helper'

RSpec.describe 'Rang des fiches dans les catalogues' do
  let(:admin) { Admin.create!(email: 'dorine@example.gouv.fr', password: 'mot-de-passe-solide') }

  before { sign_in admin }

  { Demarche => {}, Solution => { categorie: 'logiciel_metier_cle_en_main' } }.each do |modele, attributs|
    describe "d’une #{modele.model_name.human.downcase} publiée" do
      let!(:fiche) { modele.create!(nom: 'Cantine', slug: 'cantine', visible: true, **attributs) }
      let(:cle) { modele.model_name.param_key }
      let(:fiche_admin) { "/admin/#{modele.model_name.route_key}/#{fiche.id}" }

      def champ_rang = response.parsed_body.at_css("input[name='#{cle}[ordre]']")
      def libelle_rang = response.parsed_body.at_css("label[for='#{champ_rang['id']}']").children.first.text.squish
      def erreurs = response.parsed_body.css('.fr-message--error').map { it.text.squish }

      it 'se saisit sous le libellé « Rang » et attend la publication du brouillon' do
        patch fiche_admin, params: { cle => { ordre: '3' } }
        expect(fiche.reload.ordre).to be_nil

        get "#{fiche_admin}/edit"
        expect(libelle_rang).to eq('Rang')
        expect(champ_rang['value']).to eq('3')

        patch fiche_admin, params: { cle => { visible: '1' } }
        expect(fiche.reload.ordre).to eq(3)
      end

      it 'se vide pour rendre la fiche à l’ordre alphabétique' do
        fiche.update!(ordre: 2)

        patch fiche_admin, params: { cle => { ordre: '', visible: '1' } }

        expect(fiche.reload.ordre).to be_nil
      end

      it 'refuse dès le brouillon un rang qui n’est pas un nombre entier, sans le tronquer en silence' do
        fiche.update!(ordre: 1)

        patch fiche_admin, params: { cle => { ordre: '1.5' } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(erreurs).to include('Rang doit être un nombre entier')
        expect(fiche.reload).to have_attributes(ordre: 1, brouillon: nil)
      end

      {
        '1.5' => 'Rang doit être un nombre entier',
        '0' => 'Rang doit être supérieur à 0',
        '-2' => 'Rang doit être supérieur à 0',
        'abc' => 'Rang doit être un nombre',
        '2147483648' => 'Rang doit être inférieur ou égal à 9999'
      }.each do |rang, message|
        it "refuse de publier le rang « #{rang} », en le disant en français" do
          patch fiche_admin, params: { cle => { ordre: rang, visible: '1' } }

          expect(response).to have_http_status(:unprocessable_content)
          expect(erreurs).to include(message)
          expect(fiche.reload.ordre).to be_nil
        end
      end
    end
  end
end
