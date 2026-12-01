require 'rails_helper'
require Rails.root.join('db/migrate/20261201110100_retirer_les_categories_cochees_des_solutions.rb')

RSpec::Matchers.define_negated_matcher :a_string_excluding, :a_string_including

RSpec.describe RetirerLesCategoriesCocheesDesSolutions do
  let(:brique) { vocabulaires(:brique_technique) }
  let(:portail) { vocabulaires(:portail_de_consultation) }
  let(:particuliers) { Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager') }

  def migrer = described_class.new.up

  it 'retire les catégories cochées sur une solution, garde ses autres mots et ceux des démarches' do
    solution = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', vocabulaires: [brique, particuliers])
    demarche = Demarche.create!(nom: 'Aides', vocabulaires: [brique, particuliers])

    ActiveRecord::Migration.suppress_messages { migrer }

    expect(solution.reload.vocabulaires).to eq([particuliers])
    expect(demarche.reload.vocabulaires).to contain_exactly(brique, particuliers)
  end

  it 'retire les catégories cochées dans le brouillon d’une solution, en gardant ses autres mots' do
    solution = Solution.create!(nom: 'Bouquet', brouillon: { 'nom' => 'Bouquet 2', 'vocabulaire_ids' => ['', brique.id.to_s, particuliers.id.to_s] })

    ActiveRecord::Migration.suppress_messages { migrer }

    expect(solution.reload.brouillon).to eq('nom' => 'Bouquet 2', 'vocabulaire_ids' => ['', particuliers.id.to_s])
  end

  it 'refuse d’être annulée, les cases retirées ne se reconstruisent pas' do
    expect { described_class.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
  end

  it 'nomme chaque solution qui perd un mot différent de sa catégorie' do
    Solution.create!(nom: 'Générateur de fichiers de contact', categorie: 'brique_logicielle', vocabulaires: [brique, portail])
    Solution.create!(nom: 'Eovia', vocabulaires: [portail])
    Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', vocabulaires: [brique])

    expect { migrer }.to output(
      a_string_including('Générateur de fichiers de contact (brique_logicielle) perd le mot « Portail de consultation »')
        .and(a_string_including('Eovia (sans catégorie) perd le mot « Portail de consultation »'))
        .and(a_string_excluding('Bouquet'))
    ).to_stdout
  end
end
