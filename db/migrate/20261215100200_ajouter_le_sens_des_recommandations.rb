class AjouterLeSensDesRecommandations < ActiveRecord::Migration[8.1]
  def change
    add_column :recommandations, :sens, :integer, null: false, default: 0
  end
end
