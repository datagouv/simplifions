require 'rails_helper'
require Rails.root.join('db/migrate/20261204100000_faire_des_types_de_solution_un_vocabulaire.rb')

RSpec.describe FaireDesTypesDeSolutionUnVocabulaire do
  let(:connection) { ActiveRecord::Base.connection }
  let(:particuliers) { Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager') }

  before do
    Vocabulaire.categorie_type_solution.delete_all
    connection.add_column :solutions, :types_solution, :string, array: true, default: [], null: false
    Solution.reset_column_information
  end

  after { Solution.reset_column_information }

  def migrer = ActiveRecord::Migration.suppress_messages { described_class.new.up }

  def donner_les_types(solution, types)
    connection.execute("UPDATE solutions SET types_solution = ARRAY[#{types.map { connection.quote(it) }.join(', ')}]::varchar[] WHERE id = #{solution.id}")
  end

  def mot(nom) = Vocabulaire.categorie_type_solution.find_by!(nom:)

  it 'relie chaque solution aux mots de ses types, en gardant ses autres mots' do
    acheteza = Solution.create!(nom: 'Acheteza', vocabulaires: [particuliers])
    donner_les_types(acheteza, ['Profil acheteur', 'Portail agent'])

    migrer

    expect(acheteza.reload.vocabulaires).to contain_exactly(particuliers, mot('Profil acheteur'), mot('Portail agent'))
    expect(acheteza.types_solution).to eq(['Portail agent', 'Profil acheteur'])
    expect(connection.column_exists?(:solutions, :types_solution)).to be(false)
  end

  it 'crée un mot par type de l’ancienne liste, même jamais coché' do
    migrer

    expect(Vocabulaire.categorie_type_solution.order(:id).pluck(:nom)).to eq(described_class::ANCIENNE_LISTE)
    expect(mot('API').slug).to eq('api')
  end

  it 'traduit les types d’un brouillon en mots du brouillon' do
    acheteza = Solution.create!(nom: 'Acheteza', vocabulaires: [particuliers], brouillon: { 'nom' => 'Acheteza 2', 'types_solution' => ['', 'API'] })
    donner_les_types(acheteza, ['Portail agent'])

    migrer

    expect(acheteza.reload.brouillon).to eq('nom' => 'Acheteza 2', 'vocabulaire_ids' => [particuliers.id.to_s, mot('API').id.to_s])
  end

  it 'ajoute les types publiés à un brouillon qui a ses propres mots, pour ne pas les perdre à la publication' do
    acheteza = Solution.create!(nom: 'Acheteza', brouillon: { 'vocabulaire_ids' => ['', particuliers.id.to_s] })
    donner_les_types(acheteza, ['Portail agent'])

    migrer

    expect(acheteza.reload.brouillon).to eq('vocabulaire_ids' => ['', particuliers.id.to_s, mot('Portail agent').id.to_s])
  end

  it 'refuse d’être annulée' do
    expect { described_class.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
  end
end
