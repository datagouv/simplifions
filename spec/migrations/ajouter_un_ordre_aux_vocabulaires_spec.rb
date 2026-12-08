require 'rails_helper'
require Rails.root.join('db/migrate/20261204120000_ajouter_un_ordre_aux_vocabulaires.rb')

RSpec.describe AjouterUnOrdreAuxVocabulaires do
  let(:connection) { ActiveRecord::Base.connection }

  before do
    connection.remove_column :vocabulaires, :ordre
    Vocabulaire.reset_column_information
  end

  after { Vocabulaire.reset_column_information }

  it 'numérote chaque catégorie dans l’ordre de création, pour que rien ne bouge au départ' do
    %w[Particuliers Entreprises].each { Vocabulaire.create!(nom: it, slug: it.downcase, categorie: 'usager') }

    ActiveRecord::Migration.suppress_messages { described_class.new.up }
    Vocabulaire.reset_column_information

    expect(Vocabulaire.categorie_usager.order(:id).pluck(:ordre)).to eq([1, 2])
    expect(Vocabulaire.categorie_solution.order(:id).pluck(:ordre)).to eq([1, 2, 3, 4, 5, 6])
  end
end
