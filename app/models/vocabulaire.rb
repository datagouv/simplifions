class Vocabulaire < ApplicationRecord
  include Rangeable

  has_paper_trail

  LIBELLES = {
    'acces-facile' => 'Accès facile',
    'dlnuf' => 'Dites-le nous une fois',
    'proactivite' => 'Proactivité',
    'brique-technique' => 'API, données, brique logicielle',
    'logiciel-metier' => 'Logiciel métier "clé en main"',
    'portail-consultation' => 'Site de consultation'
  }.freeze

  validates :nom, presence: true
  def self.ransackable_attributes(_auth_object = nil) = %w[nom]
  normalizes :grist_id, :slug, with: ->(valeur) { valeur.presence }
  validates :grist_id, uniqueness: true, allow_nil: true
  validates :slug, presence: true, format: { with: FORMAT_SLUG, message: :format_slug, allow_nil: true }
  validates :categorie, presence: true

  has_and_belongs_to_many :demarches
  has_and_belongs_to_many :solutions
  def solutions_rattachees = nature ? Solution.where(categorie: nature) : solutions
  def nombre_de_solutions = nature ? solutions_rattachees.count : solutions.size
  def self.ajoutable_dans?(categorie) = categorie != 'solution'

  enum :categorie, %w[usager type_simplification solution type_solution].index_with(&:itself), prefix: true
  enum :nature, Solution.categories, prefix: true
  validates :nature, uniqueness: true, allow_nil: true
  validates :categorie, inclusion: { in: %w[solution], message: :categorie_de_solution_fixe }, if: :nature?
  before_destroy :garder_la_categorie_de_solution, if: :nature?
  validates :slug, inclusion: { in: %w[api], message: :slug_du_type_api }, if: :type_api_en_base?
  validates :categorie, inclusion: { in: %w[type_solution], message: :categorie_du_type_api }, if: :type_api_en_base?
  before_destroy :garder_le_type_api, if: :type_api_en_base?

  scope :ranges, -> { order(arel_table[:ordre].asc.nulls_last, arel_table[:id]) }
  def rangeable? = !categorie_solution?
  def rangees = Vocabulaire.where(categorie:).ranges.to_a
  def ranger_a(rang) = (update!(ordre: rang) unless ordre == rang)
  def deplacer_a(position) = rangeable? ? super : refuser_le_rangement
  def position = (rang if persisted? && rangeable?)
  def placer_en(position) = position.blank? || position.to_i == rang || deplacer_a(position.to_i)

  scope :proposables, -> { where(nature: [nil, *natures.keys - Solution::HORS_FICHES]) }
  def self.choix_des_natures = in_order_of(:nature, natures.keys).pluck(:nom, :nature)
  def self.nom_de(nature) = (where(nature:).pick(:nom) if nature)
  def proposable? = Solution::HORS_FICHES.exclude?(nature)
  def type_api_en_base? = categorie_in_database == 'type_solution' && slug_in_database == 'api'

  def self.choix = ranges.map { |vocabulaire| [vocabulaire.libelle, vocabulaire.slug] }

  def libelle = LIBELLES[slug] || nom

  private

  def refuser_le_rangement
    errors.add(:base, :ordre_fixe, nom:)
    false
  end

  def garder_la_categorie_de_solution
    errors.add(:base, :categorie_de_solution, nom:)
    throw :abort
  end

  def garder_le_type_api
    errors.add(:base, :type_api, nom:)
    throw :abort
  end
end
