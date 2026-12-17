module Rangeable
  def deplacer_a(position)
    voisines = rangees.reject { it.id == id }
    renumeroter(voisines.insert(position.clamp(1, voisines.size + 1) - 1, self))
  end

  def deplacer_parmi(fenetre, liste, position)
    voisines = fenetre - [self]
    depart = fenetre.index(self)
    arrivee = position.clamp(1, voisines.size + 1) - 1
    return true if arrivee == depart

    autres = liste.select { it.ordre || it.in?(fenetre) } - [self]
    renumeroter(autres.insert(place_parmi(autres, voisines, arrivee, monte: arrivee < depart), self))
  end

  def deplacer_d_un_rang(sens) = deplacer_a(rang + (sens == 'monter' ? -1 : 1))
  def rang = rangees.map(&:id).index(id).to_i + 1

  private

  def place_parmi(autres, voisines, arrivee, monte:) = monte ? autres.index(voisines[arrivee]) : autres.index(voisines[arrivee - 1]) + 1

  def renumeroter(liste)
    transaction { liste.each.with_index(1) { |rangee, rang| rangee.ranger_a(rang) } }
    true
  rescue ActiveRecord::RecordInvalid => e
    errors.merge!(e.record.errors)
    false
  end
end
