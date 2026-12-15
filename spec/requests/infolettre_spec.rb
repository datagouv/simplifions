require 'rails_helper'

RSpec.describe 'Infolettre' do
  describe 'GET /infolettre/confirmee' do
    it 'ramène à l’accueil celui qui a cliqué le lien de l’e-mail de Brevo, avec la confirmation de son inscription' do
      get '/infolettre/confirmee'

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response.parsed_body.at('main .fr-alert').text.strip)
        .to eq('Votre inscription est confirmée : vous recevrez la lettre d’information de Simplifions.')
    end
  end
end
