require 'rails_helper'

RSpec.describe SolutionsHelper do
  describe '#donnees_de_la_brique' do
    let(:logiciel) { Solution.new(nom: 'Profil acheteur') }
    let(:brique) { Solution.new(nom: 'Pass marché') }

    def donnees(*categories) = categories.map { Solution.new(categorie: it) }

    it 'nomme ce que la brique donne : une API, des jeux de données, ou les deux' do
      expect(helper.donnees_de_la_brique(donnees('api'), logiciel, brique)).to eq('L’API utilisable par « Profil acheteur » via « Pass marché »')
      expect(helper.donnees_de_la_brique(donnees('base_de_donnees', 'base_de_donnees'), logiciel, brique))
        .to eq('2 jeux de données utilisables par « Profil acheteur » via « Pass marché »')
      expect(helper.donnees_de_la_brique(donnees('api', 'base_de_donnees', 'api'), logiciel, brique))
        .to eq('3 API et jeux de données utilisables par « Profil acheteur » via « Pass marché »')
    end
  end
end
