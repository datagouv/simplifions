module CheminsHelper
  LONGUEUR_MAX_D_UN_NOM_DE_CHEMIN = 28

  def ligne_du_chemin(chemin, prefixe:, classe: nil, avec_liens: true)
    return unless chemin&.par_une_brique?

    tag.span(mention_du_chemin(chemin, prefixe:, avec_liens:), class: ['mention-du-chemin fr-text--xs fr-text-mention--grey fr-mb-0', classe])
  end

  def phrase_du_chemin(chemin, solution:, prefixe:, suivie_de_l_api: false)
    morceaux = [debut_de_la_phrase_du_chemin(chemin, solution, prefixe), partiel_du_chemin(chemin), ("\u00a0:" if suivie_de_l_api)]
    tag.span(safe_join(morceaux.compact), class: ['mention-du-chemin fr-text--xs fr-text-mention--grey', suivie_de_l_api ? 'fr-mb-2w' : 'fr-mb-0'])
  end

  def debut_de_la_phrase_du_chemin(chemin, solution, prefixe)
    sources, autres = chemin.via.partition(&:categorie_systeme_source?)
    debut = sujet_de_la_phrase_du_chemin(chemin, solution)
    return safe_join([debut, 'ces informations via ', safe_join(autres.map { nom_de_chemin(it, prefixe:) }, ', ')]) if autres.any?

    "#{debut}les informations de cette API, en étant branchée à la source directement (#{sources.map(&:nom).join(', ')})"
  end

  def sujet_de_la_phrase_du_chemin(chemin, solution)
    return "La solution #{solution.nom} récupère " unless chemin.en_direct

    "La solution #{solution.nom} intègre #{designation_definie(chemin.en_direct)} « #{chemin.en_direct.nom} » en direct, et récupère aussi "
  end

  def designation(solution) = solution.categorie_base_de_donnees? ? 'jeu de données' : 'API'
  def designation_definie(solution) = solution.categorie_base_de_donnees? ? 'le jeu de données' : "l'API"

  def partiel_du_chemin(chemin) = (" · partiel : sans #{chemin.manquantes.map(&:nom).join(', ')}" if chemin.partiel?)

  def mention_du_chemin(chemin, prefixe:, avec_liens:)
    debut = chemin.en_direct ? "#{designation(chemin.en_direct)} « #{chemin.en_direct.nom} » et via " : 'via '
    safe_join([debut, noms_des_chemins(chemin.via, prefixe:, avec_liens:), partiel_du_chemin(chemin)].compact)
  end

  def noms_des_chemins(solutions, prefixe:, avec_liens: true)
    sources, autres = solutions.partition(&:categorie_systeme_source?)
    morceaux = autres.map { avec_liens ? nom_de_chemin(it, prefixe:) : it.nom }
    morceaux << "la source directement (#{sources.map(&:nom).join(', ')})" if sources.any?
    safe_join(morceaux, ', ')
  end

  def chemins_de_la_tuile(via, prefixe:, quantite:)
    return noms_des_chemins(via, prefixe:) if via.one? || via.all?(&:categorie_systeme_source?)

    "#{quantite} #{nature_des_chemins(via)}"
  end

  def nature_des_chemins(via)
    if via.all?(&:categorie_api?) then 'API'
    elsif via.all?(&:categorie_base_de_donnees?) then 'jeux de données'
    else 'sources'
    end
  end

  def nom_de_chemin(solution, prefixe:)
    return solution.nom unless solution.page_publique?
    return link_to(solution.nom, solution_path(solution.slug)) if solution.nom.length <= LONGUEUR_MAX_D_UN_NOM_DE_CHEMIN

    lien_abrege_avec_infobulle(solution, "infobulle-#{prefixe}-#{solution.id}")
  end

  def lien_abrege_avec_infobulle(solution, infobulle)
    abrege = truncate(solution.nom, length: LONGUEUR_MAX_D_UN_NOM_DE_CHEMIN, omission: '…')
    safe_join([link_to(abrege, solution_path(solution.slug), aria: { label: solution.nom, describedby: infobulle }),
               tag.span(solution.nom, class: 'fr-tooltip fr-placement', id: infobulle, role: 'tooltip', aria: { hidden: true })])
  end
end
