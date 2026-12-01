class RetirerLesCategoriesCocheesDesSolutions < ActiveRecord::Migration[8.1]
  CATEGORIES = "SELECT id FROM vocabulaires WHERE categorie = 'solution'".freeze

  def up
    nommer_les_mots_differents_de_la_categorie
    safety_assured do
      execute "DELETE FROM solutions_vocabulaires WHERE vocabulaire_id IN (#{CATEGORIES})"
      execute <<~SQL.squish
        UPDATE solutions SET brouillon = jsonb_set(brouillon, '{vocabulaire_ids}', (
          SELECT COALESCE(jsonb_agg(mot ORDER BY rang), '[]'::jsonb)
          FROM jsonb_array_elements_text(brouillon->'vocabulaire_ids') WITH ORDINALITY AS mots(mot, rang)
          WHERE mot NOT IN (SELECT id::text FROM (#{CATEGORIES}) AS categories)
        ))
        WHERE jsonb_typeof(brouillon->'vocabulaire_ids') = 'array'
      SQL
    end
  end

  def down = raise(ActiveRecord::IrreversibleMigration)

  private

  def nommer_les_mots_differents_de_la_categorie
    select_rows(<<~SQL.squish).each { |solution, mot, categorie| say "#{solution} (#{categorie || 'sans catégorie'}) perd le mot « #{mot} »" }
      SELECT solutions.nom, vocabulaires.nom, solutions.categorie
      FROM solutions_vocabulaires
      JOIN solutions ON solutions.id = solutions_vocabulaires.solution_id
      JOIN vocabulaires ON vocabulaires.id = solutions_vocabulaires.vocabulaire_id
      WHERE vocabulaires.categorie = 'solution' AND vocabulaires.nature IS DISTINCT FROM solutions.categorie
      ORDER BY solutions.nom
    SQL
  end
end
