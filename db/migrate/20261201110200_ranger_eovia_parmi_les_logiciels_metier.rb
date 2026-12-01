class RangerEoviaParmiLesLogicielsMetier < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute <<~SQL.squish
        UPDATE solutions
        SET categorie = 'logiciel_metier_cle_en_main', types_solution = ARRAY['Portail usagers', 'Portail agent']
        WHERE nom = 'Eovia' AND categorie IS NULL
      SQL
    end
  end

  def down; end
end
