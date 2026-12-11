class AjouterAUneFicheAuxSolutions < ActiveRecord::Migration[8.1]
  def change
    add_column :solutions, :a_une_fiche, :boolean, default: false, null: false
  end
end
