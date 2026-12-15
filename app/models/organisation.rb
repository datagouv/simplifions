class Organisation < ApplicationRecord
  has_paper_trail

  PUBLIC_OU_PRIVE = %w[Public Privé].freeze

  validates :nom, presence: true
  def self.ransackable_attributes(_auth_object = nil) = %w[nom]
  normalizes :grist_id, with: ->(valeur) { valeur.presence }
  validates :grist_id, uniqueness: true, allow_nil: true
  validates :public_ou_prive, inclusion: { in: PUBLIC_OU_PRIVE }, allow_blank: true

  has_and_belongs_to_many :solutions

  scope :du_nom, lambda { |nom|
    where('unaccent(lower(:nom)) IN (unaccent(lower(btrim(nom))), unaccent(lower(btrim(nom_long))))', nom: nom.to_s.squish)
  }

  def publique? = public_ou_prive == 'Public'
  def privee? = public_ou_prive == 'Privé'

  def solutions_rendues_privees
    return Solution.none unless publique?

    autres_publiques = Organisation.where(public_ou_prive: 'Public').where.not(id:)
    solutions.avec_page.where.not(id: Solution.joins(:organisations).merge(autres_publiques))
  end
end
