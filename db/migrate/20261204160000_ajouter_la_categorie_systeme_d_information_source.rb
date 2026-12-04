class AjouterLaCategorieSystemeDInformationSource < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute <<~SQL.squish
        INSERT INTO vocabulaires (nom, slug, categorie, nature, created_at, updated_at)
        VALUES ('Système d’information source', 'systeme-d-information-source', 'solution', 'systeme_source', NOW(), NOW())
      SQL
    end
  end

  def down
    execute "DELETE FROM vocabulaires WHERE nature = 'systeme_source'"
  end
end
