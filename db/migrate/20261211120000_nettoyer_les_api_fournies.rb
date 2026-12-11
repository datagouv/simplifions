class NettoyerLesApiFournies < ActiveRecord::Migration[8.1]
  FOURNIES = "SELECT id::text FROM integrations WHERE type_integration = 'expose'".freeze

  def up
    safety_assured do
      execute "UPDATE integrations SET statut = NULL WHERE type_integration = 'expose' AND statut IS NOT NULL"
      execute "DELETE FROM demarches_integrations WHERE integration_id IN (SELECT id FROM integrations WHERE type_integration = 'expose')"
      execute <<~SQL.squish
        UPDATE demarches SET brouillon = jsonb_set(brouillon, '{integration_ids}', (
          SELECT COALESCE(jsonb_agg(id ORDER BY rang), '[]'::jsonb)
          FROM jsonb_array_elements(brouillon->'integration_ids') WITH ORDINALITY AS cochee(id, rang)
          WHERE id #>> '{}' NOT IN (#{FOURNIES})
        ))
        WHERE brouillon ? 'integration_ids'
          AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(brouillon->'integration_ids') AS cochee(id) WHERE id IN (#{FOURNIES}))
      SQL
    end
  end

  def down; end
end
