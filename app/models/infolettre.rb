class Infolettre
  include ActiveModel::Model
  include ActiveModel::Attributes

  BREVO = URI('https://api.brevo.com/v3/contacts/doubleOptinConfirmation')
  LISTE = 11
  MODELE_DOUBLE_OPT_IN = 13

  attribute :email, :string
  attribute :adresse_de_retour, :string
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }

  def inscrire
    reponse = demander_la_confirmation
    return true if reponse.is_a?(Net::HTTPSuccess)

    Sentry.capture_message("Inscription à l’infolettre refusée par Brevo : HTTP #{reponse.code}", extra: motif_du_refus(reponse))
    false
  rescue KeyError, Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError, EOFError => e
    Sentry.capture_exception(e)
    false
  end

  private

  def cle_api = Rails.application.credentials.fetch(:brevo_api_key).presence || raise(KeyError, 'credentials.brevo_api_key vide')

  def demander_la_confirmation
    corps = demande.to_json
    entetes = { 'api-key' => cle_api, 'Content-Type' => 'application/json', 'Accept' => 'application/json' }
    Net::HTTP.start(BREVO.host, BREVO.port, use_ssl: true, open_timeout: 5, read_timeout: 5) do |http|
      http.post(BREVO.path, corps, entetes)
    end
  end

  def motif_du_refus(reponse)
    motif = JSON.parse(reponse.body.to_s)
    return {} unless motif.is_a?(Hash)

    motif.slice('code', 'message').transform_values { |texte| sans_adresse(texte.to_s.scrub) }
  rescue JSON::ParserError
    {}
  end

  def sans_adresse(texte)
    masque = texte.gsub(/#{Regexp.escape(email)}/i, '[adresse]')
    masque.match?(/@|%40/) ? '[texte retiré : il peut contenir une adresse]' : masque
  end

  def demande
    { email:, includeListIds: [LISTE], templateId: MODELE_DOUBLE_OPT_IN,
      redirectionUrl: adresse_de_retour }
  end
end
