require 'rails_helper'
require Rails.root.join('db/migrate/20261201100000_dater_les_fiches_venues_du_grist.rb')

RSpec.describe DaterLesFichesVenuesDuGrist do
  let(:premier_import) { Time.zone.local(2026, 9, 22, 10) }
  let(:modification_grist) { Time.zone.local(2026, 9, 11) }
  let(:creation_grist) { Time.zone.local(2025, 9, 29) }

  def migrer = ActiveRecord::Migration.suppress_messages { described_class.new.up }

  [Demarche, Solution].each do |modele|
    it "date une fiche #{modele.table_name} modifiée dans le Grist avant le premier import du jour de cette modification" do
      fiche = modele.create!(nom: 'COMEDEC', grist_id: 'rec1', created_at: premier_import, modifie_le: modification_grist)

      migrer

      expect(fiche.reload.cree_le).to eq(modification_grist)
    end

    it "date une fiche #{modele.table_name} modifiée après le premier import du jour de cet import" do
      fiche = modele.create!(nom: 'Récente', grist_id: 'rec1', created_at: premier_import, modifie_le: premier_import + 1.day)

      migrer

      expect(fiche.reload.cree_le).to eq(premier_import)
    end

    it "garde la date de création d'une fiche #{modele.table_name} qui en a une" do
      fiche = modele.create!(nom: 'Datée', grist_id: 'rec1', cree_le: creation_grist, created_at: premier_import, modifie_le: modification_grist)

      migrer

      expect(fiche.reload.cree_le).to eq(creation_grist)
    end
  end
end
