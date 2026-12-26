class Infolettre
  include ActiveModel::Model
  include ActiveModel::Attributes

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

  def demander_la_confirmation
    BrevoClient.new.inscrire_avec_double_opt_in(email:, listes: [LISTE], modele: MODELE_DOUBLE_OPT_IN, adresse_de_retour:)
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
end
