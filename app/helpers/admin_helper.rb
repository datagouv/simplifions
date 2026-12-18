module AdminHelper
  BLOCS_DE_LA_DEMARCHE = {
    'En-tête modifié' => ['demarche_nom', %w[icone nom description_courte publics]],
    'Adresse de la page modifiée : l’ancienne adresse ne mènera plus à la démarche' => ['demarche_slug', %w[slug]],
    'Contexte modifié' => ['demarche_contexte', %w[contexte]],
    'Cadre juridique modifié' => ['demarche_cadre_juridique', %w[cadre_juridique]],
    'Intégrations modifiées' => ['bloc-solutions-recommandees', %w[integration_ids]],
    'Title SEO modifié' => ['demarche_titre_seo', %w[titre_seo]],
    'Mots-clés modifiés' => ['demarche_mots_clefs', %w[mots_clefs]],
    'Fournisseurs de services modifiés' => ['demarche_type_acteur_ids', %w[type_acteur_ids]],
    'Vocabulaires modifiés' => ['demarche_vocabulaire_ids', %w[vocabulaires]]
  }.freeze
  ORDRES = {
    'niveau_2' => ['Ordre des solutions recommandées modifié', 'bloc-solutions-recommandees'],
    'niveau_1' => ['Ordre des données utiles modifié', 'bloc-solutions-recommandees']
  }.freeze

  def avec_retours_a_la_ligne(texte) = safe_join(texte.split("\n"), tag.br)

  def rubrique_admin_ouverte?(modele) = (params[:type] || controller_name) == modele.model_name.route_key

  def lien_rubrique_admin(modele)
    liste = polymorphic_path([:admin, modele])
    link_to modele.model_name.human(count: 2), liste, class: 'fr-nav__link',
      aria: { current: ((current_page?(liste) ? 'page' : 'true') if rubrique_admin_ouverte?(modele)) }
  end

  def fenetre_des_integrations(carte) = "integrations-#{carte ? dom_id(carte) : 'rattachees-a-aucune-solution'}"
  def fenetre_des_donnees_utiles(carte) = "donnees-utiles-#{carte ? dom_id(carte) : 'rattachees-a-aucune-solution'}"

  def nom_de_la_recommandation(recommandation, nom) = recommandation.retiree? ? tag.s(nom, class: 'fr-text-mention--grey') : nom

  def avertissement_de_partage(form)
    tag.div(class: 'fr-messages-group', id: form.field_id(:parametres_a_saisir, :avertissement), aria: { live: 'polite' }) do
      tag.p(t('admin.parametres_a_vider'), class: 'fr-message fr-message--warning fr-hidden', data: { avertissement_de_partage: true })
    end
  end

  def aide_url_demande_acces(solution)
    return true unless solution

    url = solution.url_demande_acces.presence
    url ? "#{t('activerecord.hints.recommandation.url_demande_acces')} : #{url}" : 'La solution n’a pas de lien de demande d’accès : sans URL spécifique pour cette démarche, aucun bouton n’est affiché.'
  end

  def texte_sans_brouillon(ligne)
    return t('admin.sans_brouillon') unless ligne.has_attribute?(:brouillon)
    return t('admin.aucun_brouillon') if ligne.passe_par_un_brouillon?

    t(ligne.has_attribute?(:visible) ? 'admin.fiche_masquee' : 'admin.sans_brouillon')
  end

  def adresse_de_la_page(ligne)
    return if ligne.try(:fiche?) == false

    slug = ligne.brouillon.to_h.fetch('slug', ligne.slug)
    return 'Slug de la page : à choisir' if slug.blank?

    public_send("#{ligne.model_name.singular_route_key}_url", slug).delete_prefix(request.protocol)
  end

  def organisation_absente_de_la_liste(solution)
    solution.datagouv_organisation.presence unless solution.uid_datagouv_changed? || solution.organisation_de_datagouv
  end

  def message_d_organisation_absente(nom) = "data.gouv.fr indique l’organisation « #{nom} », absente de la liste Organisations."

  def effet_du_changement_de_categorie(solution, categorie)
    return 'Catégorie actuelle.' if categorie == solution.categorie

    refus = solution.refus_de_categorie(categorie)
    return t("admin.categorie_refusee.#{refus}") if refus

    effaces = solution.champs_effaces_par(categorie).map { Solution.human_attribute_name(it) }
    effaces.any? ? "Efface : #{effaces.join(', ')}." : 'Rien n’est effacé.'
  end

  def changements_a_publier(demarche)
    return [] unless demarche.visible?

    champs = demarche.brouillon? ? champs_a_publier(demarche) : []
    blocs = BLOCS_DE_LA_DEMARCHE.filter_map { |libelle, (ancre, champs_du_bloc)| [libelle, ancre] if champs.intersect?(champs_du_bloc) }
    blocs + recommandations_a_publier(dans_l_ordre_de_la_fiche(demarche))
  end

  private

  def dans_l_ordre_de_la_fiche(demarche)
    fiche = demarche.recommandations.sur_la_fiche
    donnees = Demarche.donnees_par_carte(fiche)
    rangs = (fiche.select(&:niveau_2?).flat_map { [it, *donnees[it]] } + donnees.fetch(nil, [])).map(&:id)
    demarche.recommandations_en_brouillon.includes(:solution).sort_by { [rangs.index(it.id) || rangs.size, it.id] }
  end

  def recommandations_a_publier(recommandations)
    champs = recommandations.index_with(&:champs_du_brouillon)
    nommees = champs.reject { |_, changes| changes == ['ordre'] }.keys
    nommees.map { recommandation_a_publier(it.appliquer_brouillon) } + ordres_modifies(champs)
  end

  def ordres_modifies(champs)
    deplacees = champs.select { |recommandation, changes| changes.include?('ordre') && !recommandation.ajoutee_au_brouillon? }.keys
    ORDRES.slice(*deplacees.map(&:niveau)).values
  end

  def recommandation_a_publier(recommandation)
    quoi = recommandation.niveau_2? ? 'Solution recommandée' : 'Donnée utile'
    comment = changement_de_la_recommandation(recommandation)
    ancre = recommandation.niveau_2? ? dom_id(recommandation) : 'bloc-solutions-recommandees'
    ["#{quoi} #{comment} : #{recommandation.solution.libelle_admin}", ancre]
  end

  def changement_de_la_recommandation(recommandation)
    return 'retirée' if recommandation.retiree?

    recommandation.ajoutee_au_brouillon? ? 'ajoutée' : 'modifiée'
  end

  def champs_a_publier(demarche)
    champs = demarche.champs_du_brouillon
    return champs unless champs.delete('vocabulaire_ids')

    en_brouillon = demarche.brouillon['vocabulaire_ids'].compact_blank.map(&:to_i)
    champs + Vocabulaire.where(id: (demarche.vocabulaire_ids.to_set ^ en_brouillon).to_a).map { it.categorie_usager? ? 'publics' : 'vocabulaires' }
  end

  def utilisations_du_vocabulaire(vocabulaire)
    nombres = [t('admin.vocabulaires.demarches', count: vocabulaire.demarches.size), t('admin.vocabulaires.solutions', count: vocabulaire.nombre_de_solutions)]
    nombres.compact_blank.join(' · ').presence || t('admin.vocabulaires.aucune_utilisation')
  end
end
