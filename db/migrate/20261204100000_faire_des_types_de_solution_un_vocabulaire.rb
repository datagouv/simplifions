class FaireDesTypesDeSolutionUnVocabulaire < ActiveRecord::Migration[8.1]
  ANCIENNE_LISTE = ['Portail usagers', 'Portail agent', 'Profil acheteur', 'API', 'Formulaire en ligne', 'Base de tiers',
                    "Service d'authentification", "Hub d'échange", 'Annuaire en ligne'].freeze

  def up
    ids_par_nom = creer_les_mots
    safety_assured do
      relier_les_solutions
      traduire_les_brouillons(ids_par_nom)
      remove_column :solutions, :types_solution
    end
  end

  def down = raise(ActiveRecord::IrreversibleMigration)

  private

  def creer_les_mots
    noms = (ANCIENNE_LISTE + select_values(<<~SQL.squish)).uniq.compact_blank
      SELECT DISTINCT unnest(types_solution) FROM solutions
      UNION SELECT DISTINCT jsonb_array_elements_text(brouillon->'types_solution') FROM solutions
      WHERE jsonb_typeof(brouillon->'types_solution') = 'array'
    SQL
    noms.index_with do |nom|
      select_value(<<~SQL.squish).to_s
        INSERT INTO vocabulaires (nom, slug, categorie, created_at, updated_at)
        VALUES (#{quote(nom)}, #{quote(nom.parameterize)}, 'type_solution', NOW(), NOW()) RETURNING id
      SQL
    end
  end

  def relier_les_solutions
    execute <<~SQL.squish
      INSERT INTO solutions_vocabulaires (solution_id, vocabulaire_id)
      SELECT solutions.id, vocabulaires.id FROM solutions
      JOIN vocabulaires ON vocabulaires.categorie = 'type_solution' AND vocabulaires.nom = ANY(solutions.types_solution)
    SQL
  end

  def traduire_les_brouillons(ids_par_nom)
    select_rows(<<~SQL.squish).each do |id, brouillon, publies|
      SELECT id, brouillon, to_jsonb(types_solution) FROM solutions WHERE brouillon ?| array['types_solution', 'vocabulaire_ids']
    SQL
      traduit = brouillon_traduit(id, JSON.parse(brouillon), JSON.parse(publies), ids_par_nom)
      execute "UPDATE solutions SET brouillon = #{quote(traduit.to_json)} WHERE id = #{id}"
    end
  end

  def brouillon_traduit(id, brouillon, publies, ids_par_nom)
    types = brouillon.key?('types_solution') ? brouillon.delete('types_solution') : publies
    brouillon.merge('vocabulaire_ids' => mots_du_brouillon(id, brouillon) + Array(types).filter_map { ids_par_nom[it] })
  end

  def mots_du_brouillon(id, brouillon)
    return brouillon['vocabulaire_ids'] if brouillon['vocabulaire_ids'].is_a?(Array)

    select_values(<<~SQL.squish).map(&:to_s)
      SELECT vocabulaire_id FROM solutions_vocabulaires
      JOIN vocabulaires ON vocabulaires.id = vocabulaire_id AND vocabulaires.categorie <> 'type_solution'
      WHERE solution_id = #{id} ORDER BY vocabulaire_id
    SQL
  end

  def quote(valeur) = connection.quote(valeur)
end
