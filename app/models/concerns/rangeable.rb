module Rangeable
  def deplacer_a(position)
    voisines = rangees.reject { it.id == id }
    renumeroter(voisines.insert(position.clamp(1, voisines.size + 1) - 1, self))
  end

  def prendre_la_place_de(voisine_id)
    index = rangees.map(&:id).index(voisine_id)
    return deplacer_a(index + 1) if index

    errors.add(:base, :voisine_introuvable)
    false
  end

  def deplacer_d_un_rang(sens) = deplacer_a(rang + (sens == 'monter' ? -1 : 1))
  def rang = rangees.map(&:id).index(id).to_i + 1

  private

  def renumeroter(liste)
    transaction { liste.each.with_index(1) { |rangee, rang| rangee.ranger_a(rang) } }
    true
  rescue ActiveRecord::RecordInvalid => e
    errors.merge!(e.record.errors)
    false
  end
end
