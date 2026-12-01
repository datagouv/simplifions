class DonnerLeurNatureAuxCategoriesDeSolution < ActiveRecord::Migration[8.1]
  NATURES_PAR_SLUG = {
    'brique-technique' => 'brique_logicielle',
    'logiciel-metier' => 'logiciel_metier_cle_en_main',
    'portail-consultation' => 'site_de_consultation'
  }.freeze

  def up
    add_column :vocabulaires, :nature, :string
    safety_assured { add_index :vocabulaires, :nature, unique: true }

    safety_assured do
      NATURES_PAR_SLUG.each do |slug, nature|
        execute "UPDATE vocabulaires SET nature = #{quote(nature)} WHERE categorie = 'solution' AND slug = #{quote(slug)}"
      end
      execute <<~SQL.squish
        INSERT INTO vocabulaires (nom, slug, categorie, nature, created_at, updated_at)
        VALUES ('API', 'api', 'solution', 'api', NOW(), NOW()),
               ('Jeu de données', 'jeu-de-donnees', 'solution', 'base_de_donnees', NOW(), NOW())
      SQL
    end
  end

  def down
    execute "DELETE FROM vocabulaires WHERE nature IN ('api', 'base_de_donnees')"
    remove_column :vocabulaires, :nature
  end

  private

  def quote(valeur) = connection.quote(valeur)
end
