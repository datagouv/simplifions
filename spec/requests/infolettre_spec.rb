require 'rails_helper'

RSpec.describe 'Infolettre' do
  def credentials_factices
    credentials = Rails.application.credentials
    allow(credentials).to receive(:fetch).and_call_original
    allow(credentials).to receive(:fetch).with(:brevo_api_key).and_return('cle-factice')
  end

  describe 'POST /infolettre' do
    let(:brevo) { 'https://api.brevo.com/v3/contacts/doubleOptinConfirmation' }
    let(:page_d_origine) { 'http://www.example.com/demarches?q=cantine' }

    before do
      credentials_factices
      allow(Sentry).to receive(:capture_message).and_return(instance_double(Sentry::ErrorEvent))
      allow(Sentry).to receive(:capture_exception)
      stub_request(:post, brevo).to_return(status: 201, body: '{}')
    end

    def s_inscrire(email:, reference: '', headers: { 'Referer' => page_d_origine })
      post '/infolettre', params: { infolettre: { email:, reference: } }, headers:
    end

    it 'demande à Brevo l’e-mail de confirmation, puis ramène l’usager au bloc de la page qu’il lisait' do
      s_inscrire(email: 'nom@example.com')

      demande_de_confirmation = {
        headers: { 'api-key' => 'cle-factice', 'Content-Type' => 'application/json' },
        body: { email: 'nom@example.com', includeListIds: [11], templateId: 13,
                redirectionUrl: 'http://www.example.com/infolettre/confirmee' }
      }
      expect(a_request(:post, brevo).with(demande_de_confirmation)).to have_been_made.once
      expect(response).to redirect_to("#{page_d_origine}#infolettre_email")
      expect(flash[:infolettre]).to eq('demande_envoyee')
    end

    it 'construit le lien de l’e-mail sur l’adresse du site, jamais sur l’en-tête Host de la demande' do
      Rails.configuration.x.adresse_du_site = 'https://simplifions.data.gouv.fr'
      host! 'pirate.example'
      s_inscrire(email: 'nom@example.com', headers: { 'Referer' => 'http://pirate.example/' })

      expect(a_request(:post, brevo).with(body: hash_including(redirectionUrl: 'https://simplifions.data.gouv.fr/infolettre/confirmee')))
        .to have_been_made.once
    ensure
      Rails.configuration.x.adresse_du_site = nil
    end

    it 'ne renvoie jamais vers un autre site que celui de la demande' do
      s_inscrire(email: 'nom@example.com', headers: { 'Referer' => 'https://pirate.example/' })

      expect(response).to redirect_to('/#infolettre_email')
    end

    it 'refuse une adresse mal écrite sans rien envoyer à Brevo' do
      s_inscrire(email: 'nom@')

      expect(a_request(:post, brevo)).not_to have_been_made
      expect(response).to redirect_to("#{page_d_origine}#infolettre_email")
      expect(flash[:infolettre]).to eq('adresse_invalide')
    end

    it 'refuse sans erreur serveur un envoi qui n’a pas la forme du formulaire' do
      post '/infolettre', params: { infolettre: 'x' }

      expect(response).to have_http_status(:bad_request)
      expect(a_request(:post, brevo)).not_to have_been_made
    end

    it 'répond à un robot qui remplit le champ piège comme à un usager, sans rien envoyer à Brevo' do
      s_inscrire(email: 'robot@example.com', reference: 'rempli')

      expect(a_request(:post, brevo)).not_to have_been_made
      expect(flash[:infolettre]).to eq('demande_envoyee')
    end

    it 'prévient l’usager, et dit à l’équipe le motif du refus de Brevo sans l’adresse' do
      refus = { code: 'invalid_parameter', message: 'Nom+Info@Example.com is blocked', contact: 'nom+info@example.com' }
      stub_request(:post, brevo).to_return(status: 400, body: refus.to_json)

      s_inscrire(email: 'nom+info@example.com')

      expect(flash[:infolettre]).to eq('echec')
      expect(Sentry).to have_received(:capture_message)
        .with('Inscription à l’infolettre refusée par Brevo : HTTP 400',
          extra: { 'code' => 'invalid_parameter', 'message' => '[adresse] is blocked' })
    end

    ['', '<html>', '[]'].each do |corps|
      it "prévient l’usager et l’équipe quand Brevo refuse sans motif lisible (#{corps.inspect})" do
        stub_request(:post, brevo).to_return(status: 400, body: corps)

        s_inscrire(email: 'nom@example.com')

        expect(flash[:infolettre]).to eq('echec')
        expect(Sentry).to have_received(:capture_message)
          .with('Inscription à l’infolettre refusée par Brevo : HTTP 400', extra: {})
      end
    end

    it 'prévient l’usager et l’équipe quand le motif de Brevo contient un octet illisible' do
      stub_request(:post, brevo).to_return(status: 400, body: "{\"message\":\"refus\xE9 nom@example.com\"}".b)

      s_inscrire(email: 'nom@example.com')

      expect(flash[:infolettre]).to eq('echec')
      expect(Sentry).to have_received(:capture_message)
        .with('Inscription à l’infolettre refusée par Brevo : HTTP 400', extra: { 'message' => "refus\uFFFD [adresse]" })
    end

    {
      'encodée pour une URL' => 'Nom%2BInfo%40example.com is blocked',
      'coupée par un octet illisible' => "nom+in\xE9fo@example.com is blocked",
      'dont le + est devenu une espace' => 'nom info@example.com is blocked'
    }.each do |forme, message|
      it "retire de l’alerte un motif qui cite l’adresse #{forme}" do
        stub_request(:post, brevo).to_return(status: 400, body: "{\"code\":\"invalid_parameter\",\"message\":\"#{message}\"}".b)

        s_inscrire(email: 'nom+info@example.com')

        expect(flash[:infolettre]).to eq('echec')
        expect(Sentry).to have_received(:capture_message)
          .with('Inscription à l’infolettre refusée par Brevo : HTTP 400',
            extra: { 'code' => 'invalid_parameter', 'message' => '[texte retiré : il peut contenir une adresse]' })
      end
    end

    it 'prévient l’usager et l’équipe quand le code de Brevo est un nombre et son message est nul' do
      stub_request(:post, brevo).to_return(status: 400, body: '{"code":400,"message":null}')

      s_inscrire(email: 'nom@example.com')

      expect(flash[:infolettre]).to eq('echec')
      expect(Sentry).to have_received(:capture_message)
        .with('Inscription à l’infolettre refusée par Brevo : HTTP 400', extra: { 'code' => '400', 'message' => '' })
    end

    it 'prévient l’usager et l’équipe quand Brevo ne répond pas' do
      stub_request(:post, brevo).to_timeout

      s_inscrire(email: 'nom@example.com')

      expect(flash[:infolettre]).to eq('echec')
      expect(Sentry).to have_received(:capture_exception).with(an_instance_of(Net::OpenTimeout))
    end

    it 'n’appelle plus Brevo au 4ᵉ envoi en une minute depuis la même adresse IP' do
      compteurs = ActiveSupport::Cache::MemoryStore.new
      allow(InfolettresController.cache_store).to receive(:increment) { |*args, **options| compteurs.increment(*args, **options) }

      4.times { |numero| s_inscrire(email: "nom#{numero}@example.com") }

      expect(a_request(:post, brevo)).to have_been_made.times(3)
      expect(response).to redirect_to("#{page_d_origine}#infolettre_email")
      expect(flash[:infolettre]).to eq('trop_de_demandes')
    end

    it 'prévient l’usager et l’équipe quand la clé d’API Brevo manque dans les credentials' do
      allow(Rails.application.credentials).to receive(:fetch).with(:brevo_api_key).and_return(nil)

      s_inscrire(email: 'nom@example.com')

      expect(a_request(:post, brevo)).not_to have_been_made
      expect(flash[:infolettre]).to eq('echec')
      expect(Sentry).to have_received(:capture_exception).with(an_instance_of(KeyError))
    end
  end

  describe 'le bloc d’inscription' do
    def bloc = response.parsed_body.at('#infolettre')

    it 'invite à s’abonner au-dessus du pied de page de chaque page publique' do
      get demarches_path

      expect(bloc.at('h2').text).to eq('Abonnez-vous à notre lettre d’information')
      expect(bloc.at('form')['action']).to eq('/infolettre')
      expect(bloc.at('input[type="email"]')['name']).to eq('infolettre[email]')
      expect(bloc.next_element['id']).to eq('footer')
    end

    it 'dit dans le bloc pourquoi l’adresse est refusée, sans bandeau en haut de la page' do
      post '/infolettre', params: { infolettre: { email: 'nom@' } }, headers: { 'Referer' => 'http://www.example.com/demarches' }
      follow_redirect!

      expect(bloc.at('.fr-input-group--error .fr-message--error').text.strip)
        .to eq('Saisissez une adresse e-mail valide, par exemple nom@example.com.')
      expect(bloc.at('input[type="email"]')['aria-invalid']).to eq('true')
      expect(response.parsed_body.at('main .fr-alert')).to be_nil
    end

    it 'confirme la demande dans le bloc, sans marquer le champ faux' do
      credentials_factices
      stub_request(:post, 'https://api.brevo.com/v3/contacts/doubleOptinConfirmation').to_return(status: 201, body: '{}')

      post '/infolettre', params: { infolettre: { email: 'nom@example.com' } }
      follow_redirect!

      expect(bloc.at('.fr-message--valid').text.strip)
        .to eq('Si l’adresse est valide, vous allez recevoir un e-mail pour confirmer votre inscription.')
      expect(bloc.at('input[type="email"]')['aria-invalid']).to be_nil
    end

    it 'dit que l’inscription a échoué sans marquer faux une adresse bien écrite' do
      credentials_factices
      stub_request(:post, 'https://api.brevo.com/v3/contacts/doubleOptinConfirmation').to_return(status: 500)

      post '/infolettre', params: { infolettre: { email: 'nom@example.com' } }
      follow_redirect!

      expect(bloc.at('.fr-message--error').text.strip).to eq('L’inscription n’a pas pu se faire. Réessayez dans quelques minutes.')
      expect(bloc.at('input[type="email"]')['aria-invalid']).to be_nil
    end

    it 'n’apparaît ni dans l’administration ni sur la page de connexion' do
      get new_admin_session_path
      expect(bloc).to be_nil

      sign_in Admin.create!(email: 'dorine@example.gouv.fr', password: 'mot-de-passe-solide')
      get admin_root_path
      expect(bloc).to be_nil
    end
  end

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
