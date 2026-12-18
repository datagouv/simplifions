module ApplicationHelper
  MARKDOWN = Commonmarker.new(options: {
    render: { unsafe: true, hardbreaks: true },
    extension: { table: true, strikethrough: true, autolink: true, tasklist: true, shortcodes: true }
  })
  MARKDOWN_TAGS = (Rails::HTML5::SafeListSanitizer.allowed_tags + %w[details summary table thead tbody tr th td]).freeze
  EVENEMENTS = { 'create' => 'Création', 'update' => 'Modification', 'destroy' => 'Suppression', 'brouillon' => 'Modification en brouillon',
                 'publication' => 'Publication du brouillon', 'abandon' => 'Abandon du brouillon' }.freeze

  def page_d_administration? = controller_path.start_with?('admin/')

  def conteneur_de_page = page_d_administration? ? 'fr-container fr-container-xl--fluid fr-px-md-3w' : 'fr-container'

  def liste_humaine(items) = to_sentence(items.map { tag.b(it) }, words_connector: ', ', two_words_connector: ' et ', last_word_connector: ' et ')

  def statut_rafraichissement(passage)
    return 'Aucun rafraîchissement récent.' unless passage

    "Dernier rafraîchissement : #{etat_du_passage(passage)}."
  end

  def surveille_les_modifications(objet)
    { controller: 'formulaire-modifie', formulaire_modifie_modifie_value: objet.errors.any?,
      action: 'input->formulaire-modifie#marquer change->formulaire-modifie#marquer' }
  end

  def champ_de_la_categorie(formulaire, champ)
    masque = formulaire.object.champ_masque?(champ)
    { class: ('fr-hidden' if masque), disabled: masque }
  end

  def onglet_ouvert(objet, onglets)
    choisi = params[:onglet] unless objet.errors.any?
    choisi.presence_in(onglets) || onglets.first
  end

  def fiche_admin(ligne)
    consultable = "Admin::#{ligne.model_name.route_key.camelize}Controller".constantize.action_methods.include?('show')
    consultable ? [:admin, ligne] : [:edit, :admin, ligne]
  end

  def lien_vers_la_fiche(ligne, nom)
    link_to 'Voir la fiche', fiche_admin(ligne), class: 'fr-link fr-link--sm', aria: { label: "Voir la fiche #{nom}" }
  end

  def lien_nouvel_onglet(texte, url, data: {})
    link_to texte, url, target: '_blank', rel: 'noopener', title: "#{texte} - nouvelle fenêtre", data:
  end

  def libelle_hors_regle(libelle, dans_la_regle) = dans_la_regle ? libelle : "#{libelle} (hors règle)"

  def lien_d_aide(ligne, nom)
    link_to [:admin, ligne], class: 'fr-link fr-link--sm fr-ml-1w', target: '_blank', rel: 'noopener' do
      tag.span(class: 'fr-icon-question-line fr-icon--sm', aria: { hidden: true }) + tag.span("Fiche de #{nom} (nouvel onglet)", class: 'fr-sr-only')
    end
  end

  def pagination(liste, filtres)
    gardes = [*filtres, *request.path_parameters.keys, *Kaminari::Helpers::PARAM_KEY_EXCEPT_LIST].map(&:to_s)
    paginate liste, params: (request.query_parameters.keys - gardes).index_with(nil)
  end

  def choix_de_solutions = @choix_de_solutions ||= Solution.choix_admin

  def options_traduites(modele, enum)
    modele.defined_enums.fetch(enum.to_s).keys.map { |cle| [modele.human_attribute_name("#{enum}.#{cle}"), cle] }
  end

  def titre_de_version(version)
    auteur = auteur_de_version(version)
    [EVENEMENTS.fetch(version.event), ("par #{auteur}" if auteur), "le #{l(version.created_at, format: :court)}"].compact.join(' ')
  end

  def auteur_de_version(version)
    return version.whodunnit unless version.whodunnit.to_s.match?(/\A\d+\z/)

    Admin.find_by(id: version.whodunnit)&.email || 'un compte supprimé'
  end

  def champs_changes(version, modele)
    changements = version.changeset.key?('brouillon') ? modele.changements_du_brouillon(version) : version.changeset
    changements.except('id', 'created_at', 'updated_at', 'mots').reject { |_, valeurs| valeurs.all?(&:blank?) }.to_h { |champ, valeurs|
      [modele.human_attribute_name(champ), valeurs.map { |valeur| valeur_lisible(modele, champ, valeur) }]
    }.merge(mots_changes(*changements['mots']))
  end

  def mots_changes(avant = {}, apres = {})
    (avant.keys | apres.keys).filter_map { [Vocabulaire.human_attribute_name("categorie.#{it}"), [avant[it], apres[it]]] if avant[it] != apres[it] }.to_h
  end

  def valeur_de_version(valeur)
    case valeur
    when nil, '', [] then 'Vide'
    when true, false then valeur ? 'Oui' : 'Non'
    when Array then valeur.join(', ')
    when Time then l(valeur, format: :court)
    else safe_join(valeur.to_s.lines.map(&:chomp), tag.br)
    end
  end

  def rafraichissement_en_cours?(passage) = passage.present? && !passage.finished? && !passage.failed?

  def markdown(texte)
    return '' if texte.blank?

    sanitize(MARKDOWN.to_html(texte), tags: MARKDOWN_TAGS)
  end

  private

  def valeur_lisible(modele, champ, valeur)
    valeur = modele.type_for_attribute(champ).cast(valeur)
    modele.defined_enums.key?(champ) && valeur ? modele.human_attribute_name("#{champ}.#{valeur}") : valeur
  end

  def etat_du_passage(passage)
    if passage.failed?
      "échoué (#{passage.failed_execution.message})"
    elsif passage.finished?
      "terminé le #{l(passage.finished_at, format: :court)}"
    else
      'en cours'
    end
  end
end
