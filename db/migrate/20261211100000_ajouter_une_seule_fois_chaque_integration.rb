class AjouterUneSeuleFoisChaqueIntegration < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :integrations, name: 'integrations_une_seule_fois', if_exists: true, algorithm: :concurrently
    add_index :integrations, %i[integratrice_id integree_id], unique: true, algorithm: :concurrently, name: 'integrations_une_seule_fois'
    add_unique_constraint :integrations, using_index: 'integrations_une_seule_fois', deferrable: :deferred, name: 'integrations_une_seule_fois'
    remove_index :integrations, :integratrice_id, algorithm: :concurrently
  end

  def down
    add_index :integrations, :integratrice_id, algorithm: :concurrently
    remove_unique_constraint :integrations, name: 'integrations_une_seule_fois'
  end
end
