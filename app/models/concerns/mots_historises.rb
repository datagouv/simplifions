module MotsHistorises
  extend ActiveSupport::Concern

  included do
    attribute :mots, :json
    before_save -> { self.mots = self.class.mots_de(vocabulaires) }, unless: -> { mots.nil? }
  end

  class_methods do
    def changements_du_brouillon(version)
      publiee = version.reify(dup: true)
      mots = version.changeset['brouillon'].map { mots_du_brouillon(it.to_h, publiee) }
      mots.include?(nil) || mots.uniq.one? ? super : super.merge('mots' => mots)
    end

    def mots_de(vocabulaires) = vocabulaires.group_by(&:categorie).transform_values { it.map(&:nom).sort }

    def mots_du_brouillon(brouillon, publiee)
      brouillon.key?('vocabulaire_ids') ? mots_de(Vocabulaire.where(id: brouillon['vocabulaire_ids'].compact_blank)) : publiee.mots
    end
  end

  private

  def ecrire(...)
    noter_les_mots_publies
    super
  end

  def ecrire_le_brouillon(...)
    noter_les_mots_publies
    super
  end

  def noter_les_mots_publies
    self[:mots] = persisted? ? self.class.mots_de(self.class.find(id).vocabulaires) : {}
    clear_attribute_changes(%w[mots])
  end
end
