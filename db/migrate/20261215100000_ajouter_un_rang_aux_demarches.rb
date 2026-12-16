class AjouterUnRangAuxDemarches < ActiveRecord::Migration[8.1]
  def change
    add_column :demarches, :ordre, :integer
  end
end
