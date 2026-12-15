class Demarche < ApplicationRecord
  include Brouillonnable
  include MotsHistorises
  include Cataloguable

  has_paper_trail ignore: %i[modifie_le brouillon]

  LONGUEUR_CONSEILLEE_DU_TITRE_SEO = 60

  validates :nom, presence: true
  normalizes :grist_id, :slug, with: ->(valeur) { valeur.presence }
  validates :grist_id, :slug, uniqueness: true, allow_nil: true
  validates :slug, format: { with: FORMAT_SLUG, message: :format_slug }, allow_nil: true
  validates :slug, presence: true, if: :visible?
  before_validation :tirer_le_slug_du_nom, if: -> { slug.blank? && nom.present? && !visible_in_database }
  after_validation :oublier_le_slug_tire_si_refus

  has_many :recommandations, dependent: :destroy
  has_and_belongs_to_many :vocabulaires, -> { ranges }
  has_and_belongs_to_many :types_acteurs, class_name: 'TypeActeur'
  has_and_belongs_to_many :integrations, before_add: :ecarte_si_hors_regle
  validate { integrations_ecartees.each { errors.add(:base, :integration_hors_regle, libelle: it.libelle) } }

  scope :visibles, -> { where(visible: true) }
  scope :ou_figure_deja, ->(integration) { integration.expose? ? none : where(id: Integration.where(integratrice_id: integration.integratrice_id).joins(:demarches).select('demarches.id')) }
  def self.avec_solutions_integratrices = select { it.integratrices_par_categorie.any? }
  scope :en_brouillon, -> { where.not(brouillon: nil).or(where(id: Recommandation.en_brouillon.select(:demarche_id))) }
  def page_publique? = visible? && slug.present?
  def titre_seo_trop_long? = titre_seo.to_s.length > LONGUEUR_CONSEILLEE_DU_TITRE_SEO
  def titre = "#{icone} #{nom}".strip
  def chapo = description_courte.to_s.lines.first&.strip
  def usagers = vocabulaires.select(&:categorie_usager?).map(&:nom)
  def acteurs = types_acteurs.map(&:nom).sort

  scope :recherche, ->(q) { chaque_mot_dans("unaccent(concat_ws(' ', nom, description_courte, array_to_string(mots_clefs, ' '))) ILIKE unaccent(:motif)", q) }
  def self.ransackable_attributes(_auth_object = nil) = %w[nom visible]
  def self.ransackable_scopes(_auth_object = nil) = %w[recherche en_brouillon]

  scope :pour_vocabulaire, ->(slugs) { where(id: Demarche.joins(:vocabulaires).where(vocabulaires: { slug: slugs.to_s.split(',') })) if slugs.present? }
  scope :pour_acteur, ->(slugs) { where(id: Demarche.joins(:types_acteurs).where('types_acteurs.slugs && ARRAY[?]::varchar[]', slugs.to_s.split(','))) if slugs.present? }

  def self.catalogue(params)
    visibles.pour_vocabulaire(params['target-users']).pour_vocabulaire(params['types-de-simplification'])
      .pour_vocabulaire(params['categorie-de-solution']).pour_acteur(params['fournisseurs-de-service'])
      .recherche(params['q']).dans_l_ordre_du_catalogue(params['sort'])
  end

  def mots_clefs=(valeur)
    super(valeur.is_a?(String) ? valeur.lines.map(&:strip).compact_blank : valeur)
  end

  delegate :en_brouillon, to: :recommandations, prefix: :recommandations

  def en_brouillon? = brouillon? || recommandations_en_brouillon.exists?
  def date_du_brouillon = [super, *recommandations_en_brouillon.map(&:date_du_brouillon)].compact.max
  def suppression_sans_retour_a_annoncer? = visible? || en_brouillon?

  def enregistrer(attributs)
    return super unless publication_demandee?(attributs)

    transaction { (super && publier_les_recommandations) || raise(ActiveRecord::Rollback) } || false
  end

  def abandonner_brouillon!
    transaction do
      recommandations_en_brouillon.each { it.ajoutee_au_brouillon? ? it.abandonner_avec_la_demarche! : it.abandonner_brouillon! }
      super
    end
  end

  def previsualiser
    @apercu = true
    super
  end

  def apercu? = @apercu.present?

  def recommandations_publiees
    @recommandations_publiees ||= @apercu ? cartes_telles_que_publiees : recommandations.visibles.niveau_2.includes(solution: %i[exposees organisations]).order(:ordre, :id).to_a
  end

  def cartes_a_recuperer = recommandations_publiees.reject(&:transmettre?)
  def cartes_a_transmettre = recommandations_publiees.select(&:transmettre?)

  def groupes_donnees_utiles
    @groupes_donnees_utiles ||= begin
      seules, bouquets = cartes_a_recuperer.select { it.donnees_attendues.any? }.partition { !it.solution.fiche? }
      autres = seules.flat_map(&:donnees_attendues)
      bouquets.map { [it.solution.nom, it.donnees_attendues, [it]] } + (autres.any? ? [[nil, autres, seules]] : [])
    end
  end

  def donnees_utiles = groupes_donnees_utiles.flat_map(&:second)

  def couverture_du_groupe(recommandations, solution) = recommandations.map { it.couverture(solution.id) }.transpose.map(&:sum)

  def integrees_par(solution) = cartes_a_recuperer.flat_map { it.integrees.fetch(solution.id, []) }.to_set
  def chemins_de(solution) = cartes_a_recuperer.map { it.chemins.fetch(solution.id, {}) }.reduce({}) { |chemins, autres| autres.merge(chemins) }

  def couverture(solution)
    integrees = integrees_par(solution)
    [donnees_utiles.count { integrees.include?(it.id) }, donnees_utiles.size]
  end

  def integratrices = Solution.where(id: cartes_a_recuperer.flat_map { it.solutions_integratrices.ids }).includes(:organisations, :vocabulaires)

  def integratrices_par_categorie
    @integratrices_par_categorie ||= begin
      nombres = integratrices.index_with { couverture(it).first }.select { |_solution, nombre| nombre.positive? }
      nombres.keys.sort_by { [-nombres[it], I18n.transliterate(it.nom).downcase] }
        .group_by(&:categorie).slice(*Solution::CATEGORIES_INTEGRATRICES).transform_keys(&:to_sym)
    end
  end

  def fenetre_de_donnees_integrees(recommandation_id, solution_id)
    recommandation = recommandation_id && (recommandations_publiees.find { it.id.to_s == recommandation_id } || raise(ActiveRecord::RecordNotFound))
    integratrices = recommandation ? recommandation.solutions_integratrices.to_a : integratrices_par_categorie.values.flatten
    [recommandation, integratrices.find { it.id.to_s == solution_id } || raise(ActiveRecord::RecordNotFound)]
  end

  def tableau_comparatif_utile? = donnees_utiles.size > 1 && integratrices_par_categorie.values.sum(&:size) > 1

  def self.donnees_par_carte(fiche) = rattachement(fiche.select(&:niveau_2?), fiche.select(&:niveau_1?), &:solution_id)

  def self.rattachement(cartes, elements)
    fournies = cartes.index_with { it.solution.fournies.map(&:id) }
    elements.group_by { |element| cartes.find { fournies[it].include?(yield(element)) } }
  end

  def attend?(solution_ids) = ids_attendus_par_les_cartes.intersect?(solution_ids)

  def self.attendant(solution_ids)
    recommandant = where(id: Recommandation.where(solution_id: solution_ids).select(:demarche_id))
    where(id: recommandant.filter_map { it.id if it.attend?(solution_ids) })
  end

  def integrations_autorisees
    briques = integrations.where(integratrice: Solution.categorie_brique_logicielle).select(:integratrice_id)
    Integration.consomme.where(integree_id: Integration.meme_donnee(recommandations.pluck(:solution_id))).or(Integration.consomme.where(integree_id: briques))
  end

  def integrations_proposees = integrations_autorisees.or(Integration.where(id: integration_ids))

  def integrations_par_carte(cartes)
    familles = cartes.index_with { Integration.meme_donnee(it.solution.fournies.map(&:id)) }
    cochees = Integration.where(id: integration_ids).group_by(&:integratrice_id)
    integrations_proposees.includes(integree: :vocabulaire_de_categorie, integratrice: %i[organisations vocabulaire_de_categorie]).order(:id)
      .group_by { carte_de(it.integree_id, familles, cochees, Set.new) }
  end

  private

  def ids_attendus_par_les_cartes = recommandations.niveau_2.includes(:solution).flat_map { it.donnees_attendues.map(&:id).presence || [it.solution_id] }

  def carte_de(solution_id, familles, cochees, vues)
    carte = familles.find { |_carte, famille| famille.include?(solution_id) }&.first
    return carte if carte || !vues.add?(solution_id)

    cochees.fetch(solution_id, []).lazy.filter_map { carte_de(it.integree_id, familles, cochees, vues) }.first
  end

  def cartes_telles_que_publiees
    utiles, cartes = recommandations_telles_que_publiees.partition(&:niveau_1?)
    cartes.select(&:visible?).sort_by { [it.ordre || Float::INFINITY, it.id] }.each do |carte|
      carte.apis_utiles = utiles.select { it.solution.in?(carte.solution.fournies) }.sort_by { rang_de_donnee_utile(it) }
    end
  end

  def rang_de_donnee_utile(utile)
    [utile.ordre || Float::INFINITY, utile.description ? -utile.description.length : 1, I18n.transliterate(utile.solution.nom).downcase]
  end

  def recommandations_telles_que_publiees
    a_publier = recommandations_en_brouillon.ids
    recommandations.includes(solution: %i[exposees organisations]).to_a.each { it.appliquer_brouillon if it.id.in?(a_publier) }.reject(&:retiree?)
  end

  def publier_les_recommandations
    recommandations.retirees.destroy_all
    refusee = recommandations_en_brouillon.find { !it.publier_avec_la_demarche }
    return true unless refusee

    errors.add(:base, :recommandation_refusee, libelle: refusee.solution&.libelle_admin, erreurs: refusee.errors.full_messages.to_sentence)
    false
  end

  def integrations_ecartees = @integrations_ecartees ||= []

  def ecarte_si_hors_regle(integration)
    return if integration.autorisee_pour?(self)

    integrations_ecartees << integration
    throw :abort
  end
end
