class BrevoClient
  DOUBLE_OPT_IN = URI('https://api.brevo.com/v3/contacts/doubleOptinConfirmation')

  def inscrire_avec_double_opt_in(email:, listes:, modele:, adresse_de_retour:)
    corps = { email:, includeListIds: listes, templateId: modele, redirectionUrl: adresse_de_retour }.to_json
    entetes = { 'api-key' => cle_api, 'Content-Type' => 'application/json', 'Accept' => 'application/json' }
    Net::HTTP.start(DOUBLE_OPT_IN.host, DOUBLE_OPT_IN.port, use_ssl: true, open_timeout: 5, read_timeout: 5) do |http|
      http.post(DOUBLE_OPT_IN.path, corps, entetes)
    end
  end

  private

  def cle_api = Rails.application.credentials.fetch(:brevo_api_key).presence || raise(KeyError, 'credentials.brevo_api_key vide')
end
