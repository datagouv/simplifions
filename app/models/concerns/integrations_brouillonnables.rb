module IntegrationsBrouillonnables
  extend ActiveSupport::Concern

  included do
    scope :en_brouillon, -> { where.not(brouillon: nil).or(where(id: Integration.ids_des_porteuses)) }
    before_destroy { Integration.dont_le_brouillon_touche(self).each(&:abandonner_avec_la_porteuse!) }
    before_destroy { self.utiles_retirees = Recommandation.retirer_les_utiles_fournies_par(self) }
    attr_writer :utiles_retirees
  end

  def utiles_retirees = @utiles_retirees.to_h

  def enregistrer(attributs, contexte: nil)
    return super unless publication_demandee?(attributs) || (visible? && attributs.to_h.stringify_keys['visible'] == '0')

    transaction { (super && Integration.publier_ou_confier_celles_de(self)) || raise(ActiveRecord::Rollback) } || false
  end

  def abandonner_brouillon! = transaction { super.tap { Integration.portees_par(self).each(&:abandonner_avec_la_porteuse!) } }
  def en_brouillon? = brouillon? || Integration.portees_par(self).exists?
  def date_du_brouillon = [super, *Integration.portees_par(self).map(&:date_du_brouillon)].compact.max
end
