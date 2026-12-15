class Organisation < ApplicationRecord
  has_paper_trail

  PUBLIC_OU_PRIVE = %w[Public Privé].freeze

  validates :nom, presence: true
  def self.ransackable_attributes(_auth_object = nil) = %w[nom]
  normalizes :grist_id, with: ->(valeur) { valeur.presence }
  validates :grist_id, uniqueness: true, allow_nil: true
  validates :public_ou_prive, inclusion: { in: PUBLIC_OU_PRIVE }, allow_blank: true

  has_and_belongs_to_many :solutions, validate: false
  validate :garder_publiques_les_solutions_recommandees, on: :admin, if: -> { @recommandees_publiques }
  before_destroy :garder_les_operateurs_des_solutions_recommandees

  scope :du_nom, lambda { |nom|
    where('unaccent(lower(:nom)) IN (unaccent(lower(btrim(nom))), unaccent(lower(btrim(nom_long))))', nom: nom.to_s.squish)
  }

  def publique? = public_ou_prive == 'Public'
  def privee? = public_ou_prive == 'Privé'

  def solutions_rendues_privees
    solutions.avec_page.par_libelle_admin.includes(:organisations).reject(&:privee?).select { it.privee_avec?(it.organisations - [self]) }
  end

  def enregistrer(attributs)
    transaction do
      @recommandees_publiques = recommandees_publiques_parmi([*solution_ids, *attributs[:solution_ids]])
      assign_attributes(attributs)
      save(context: :admin) || raise(ActiveRecord::Rollback)
    end || false
  end

  private

  def recommandees_publiques_parmi(ids)
    Solution.where(id: ids.compact_blank).avec_page.where(id: Recommandation.select(:solution_id)).includes(:organisations).reject(&:privee?).map(&:id)
  end

  def garder_publiques_les_solutions_recommandees
    rendues = Solution.where(id: @recommandees_publiques).par_libelle_admin.includes(:organisations).select { it.privee_avec?(operateurs_apres_enregistrement(it)) }
    return if rendues.empty?

    persisted? && public_ou_prive_changed? ? refuser_le_type(rendues) : rendues.each { refuser_la_case(it) }
  end

  def garder_les_operateurs_des_solutions_recommandees
    rendues = solutions_rendues_privees.select { it.recommandations.exists? }
    return if rendues.empty?

    errors.add(:base, :operateur_de_solutions_recommandees, nom:, solutions: avec_leurs_demarches(rendues))
    throw :abort
  end

  def refuser_le_type(rendues)
    errors.add(:public_ou_prive, :solutions_recommandees, solutions: avec_leurs_demarches(rendues), resume: I18n.t('admin.organisation.refus.type'))
  end

  def avec_leurs_demarches(solutions)
    solutions.map { "#{it.nom} (#{I18n.t('admin.organisation.demarches', count: it.recommandations.count)})" }.join(', ')
  end

  def refuser_la_case(solution)
    geste = solution_ids.include?(solution.id) ? :cochee : :decochee
    resume = I18n.t("admin.organisation.refus.#{geste}", nom: solution.nom, count: solution.recommandations.count)
    errors.add(:solution_ids, :"#{geste}_recommandee", valeur: solution.id, resume:)
  end

  def operateurs_apres_enregistrement(solution)
    solution.organisations - [self] + (solution_ids.include?(solution.id) ? [self] : [])
  end
end
