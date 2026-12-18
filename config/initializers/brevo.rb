module BrevoSettings
  IDS = if Rails.env.staging? || Rails.env.sandbox?
          { liste: 11, modele_double_opt_in: 13 }
        else
          { liste: 11, modele_double_opt_in: 13 }
        end.freeze

  def self.liste = IDS[:liste] || raise(KeyError, "BrevoSettings : liste inconnue en #{Rails.env}")

  def self.modele_double_opt_in = IDS[:modele_double_opt_in] || raise(KeyError, "BrevoSettings : modèle de double opt-in inconnu en #{Rails.env}")
end
