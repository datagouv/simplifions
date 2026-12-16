module Cataloguable
  extend ActiveSupport::Concern

  RANG_MAXIMUM = 9999
  TRIS = { '-created' => { cree_le: :desc }, '-last_modified' => { modifie_le: :desc } }.freeze

  included do
    validates :ordre, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: RANG_MAXIMUM }, allow_nil: true

    scope :dans_l_ordre_du_catalogue, lambda { |tri|
      alphabetique = Arel.sql("unaccent(lower(#{quoted_table_name}.nom))")
      tris = TRIS.merge('nom' => alphabetique)
      order(tris.fetch(tri) { [arel_table[:ordre].asc.nulls_last, alphabetique] }).order(:id)
    }
  end
end
