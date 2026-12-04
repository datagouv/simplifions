class AjouterUnOrdreAuxVocabulaires < ActiveRecord::Migration[8.1]
  def up
    add_column :vocabulaires, :ordre, :integer
    safety_assured do
      execute <<~SQL.squish
        UPDATE vocabulaires SET ordre = rangs.rang
        FROM (SELECT id, ROW_NUMBER() OVER (PARTITION BY categorie ORDER BY id) AS rang FROM vocabulaires) AS rangs
        WHERE vocabulaires.id = rangs.id
      SQL
    end
  end

  def down
    remove_column :vocabulaires, :ordre
  end
end
