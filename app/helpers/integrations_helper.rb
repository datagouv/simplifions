module IntegrationsHelper
  def couleur_integration(integrees, utiles)
    pourcentage = integrees * 100 / utiles
    if pourcentage >= 75 then 'green'
    elsif pourcentage >= 50 then 'yellow'
    elsif pourcentage >= 25 then 'orange'
    else 'red'
    end
  end

  def titre_groupe_donnees(bouquet) = bouquet || t('public.autres_donnees_utiles')

  LONGUEUR_MAX_D_UN_NOM_DE_CHEMIN = 28

  def description_de_donnee?(donnee) = DataserviceCardComponent.badge(donnee).present? || donnee.producteur.present? || donnee.uid_datagouv.present?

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

  ONGLETS_D_INTEGRATIONS = { fournies: 'api-fournies', integrees: 'api-integrees', solutions_integrees: 'solutions-integrees', fournisseuses: 'fournisseuses',
                             integratrices: 'integratrices', sources: 'sources', redistributrices: 'redistributrices' }.freeze

  def libelles_des_onglets_d_integrations(solution)
    solution.nombres_d_integrations.merge(nombres_de_redistributions(solution)).to_h do |liste, nombre|
      [ONGLETS_D_INTEGRATIONS.fetch(liste), "#{t("admin.integrations_de_la_solution.#{liste}")} (#{nombre})"]
    end
  end

  def nombres_de_redistributions(solution)
    { sources: (Integration.de_la_fiche(solution, :sources).size if solution.redistributrice_possible?),
      redistributrices: (Integration.de_la_fiche(solution, :redistributrices).size unless solution.fiche?) }.compact
  end

  def ligne_vide(liste, solution_id)
    Integration.new("#{Integration.colonne_fixe(liste)}_id": solution_id, type_integration: Integration::TYPE_DE_LISTE[liste.to_s])
  end

  def solutions_de_la_liste(liste, fiche)
    cle = { 'integratrices' => 'solutions', 'fournisseuses' => 'solutions' }.fetch(liste.to_s) { fiche&.fiche? && liste.to_s.in?(%w[integrees solutions]) ? liste.to_s : 'toutes' }
    solutions = { 'integrees' => Solution.where(categorie: Solution::HORS_FICHES), 'solutions' => Solution.fiches }.fetch(cle, Solution.all)
    (@solutions_par_liste ||= {})[cle] ||= solutions.par_libelle_admin.includes(:organisations).to_a
  end

  def avertissement_d_integration_reciproque(ligne)
    return unless ligne.persisted? && !ligne.retiree? && ligne.consomme? && ligne.integree.integre?(ligne.integratrice)

    "Attention : #{ligne.integree.nom} intègre déjà #{ligne.integratrice.nom}. Vérifiez que les deux solutions s’intègrent bien l’une l’autre."
  end

  def nom_du_choix(solution) = [solution.nom.squish, ("(#{categories_de_solution[solution.categorie]})" if solution.categorie)].compact.join(' ')
  def libelle_du_choix = ->(solution) { safe_join([solution.nom, (badge_de_categorie(solution.categorie) if solution.categorie)].compact) }

  def badge_de_categorie(categorie)
    safe_join([tag.span(' (', class: 'fr-sr-only'), tag.span(categories_de_solution[categorie], class: 'fr-badge fr-badge--sm fr-badge--no-icon fr-ml-1w'), tag.span(')', class: 'fr-sr-only')])
  end

  def categories_de_solution = @categories_de_solution ||= Vocabulaire.where.not(nature: nil).pluck(:nature, :nom).to_h

  def integrations_par_categorie_et_solution(integrations)
    ordre = Solution::CATEGORIES_INTEGRATRICES
    par_solution = integrations.sort_by { I18n.transliterate(it.integratrice.nom).downcase }.group_by(&:integratrice)
    par_solution.group_by { |solution, _| solution.categorie.presence_in(ordre) }.sort_by { |categorie, _| ordre.index(categorie) || ordre.size }
      .to_h.transform_values(&:to_h)
  end

  def demarches_a_cocher(integration, deja)
    integration.demarches_a_proposer.sort_by { [deja.include?(it.id) ? 0 : 1, I18n.transliterate(it.nom).downcase] }
  end

  def annonce_des_utiles_retirees(par_donnee)
    donnees = Solution.where(id: par_donnee.keys).pluck(:id, :nom).to_h
    par_donnee.map { |donnee_id, ids| "Démarches modifiées et publiées : #{noms_des_demarches(ids)} — « #{donnees[donnee_id.to_i]} » retirée de leurs données utiles." }.join(' ')
  end

  def noms_des_demarches(ids) = Demarche.where(id: ids).pluck(:nom).sort.join(', ')

  def libelle_de_categorie_integratrice(categorie) = categorie ? categories_de_solution[categorie] : 'Autres'

  def lignes_d_integrations(solution, liste) = [*Integration.de_la_fiche(solution, liste), ligne_vide(liste, solution.id)]
end
