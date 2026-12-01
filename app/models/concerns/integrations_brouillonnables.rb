module IntegrationsBrouillonnables
  extend ActiveSupport::Concern

  def enregistrer(attributs, contexte: nil)
    return super unless publication_demandee?(attributs)

    transaction { (super && Integration.publier_celles_de(self)) || raise(ActiveRecord::Rollback) } || false
  end

  def abandonner_brouillon! = transaction { super.tap { Integration.portees_par(self).each(&:abandonner_avec_la_porteuse!) } }
end
