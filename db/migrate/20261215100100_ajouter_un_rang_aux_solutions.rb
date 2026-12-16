class AjouterUnRangAuxSolutions < ActiveRecord::Migration[8.1]
  def change
    add_column :solutions, :ordre, :integer
  end
end
