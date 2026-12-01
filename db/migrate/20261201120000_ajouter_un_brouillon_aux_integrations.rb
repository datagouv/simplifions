class AjouterUnBrouillonAuxIntegrations < ActiveRecord::Migration[8.1]
  def change
    add_column :integrations, :brouillon, :jsonb
  end
end
