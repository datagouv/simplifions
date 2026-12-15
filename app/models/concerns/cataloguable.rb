module Cataloguable
  extend ActiveSupport::Concern

  TRIS = { '-created' => { cree_le: :desc }, '-last_modified' => { modifie_le: :desc } }.freeze

  included do
    scope :dans_l_ordre_du_catalogue, lambda { |tri|
      alphabetique = Arel.sql("unaccent(lower(#{quoted_table_name}.nom))")
      tris = TRIS.merge('nom' => alphabetique)
      order(tris.fetch(tri) { [arel_table[:ordre].asc.nulls_last, alphabetique] }).order(:id)
    }
  end
end
