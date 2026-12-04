require 'rails_helper'

RSpec.describe Vocabulaire do
  describe 'slug' do
    def erreurs(slug) = described_class.new(nom: 'Particuliers', categorie: 'usager', slug:).tap(&:validate).errors.full_messages

    it 'exige un slug fait de minuscules sans accent, de chiffres et de tirets' do
      expect(erreurs('particuliers-2')).to be_empty
      expect(erreurs(' ')).to eq(['Slug doit être rempli'])
      expect(erreurs('Particuliers')).to eq(['Slug ne doit contenir que des minuscules sans accent, des chiffres et des tirets'])
    end
  end

  describe 'nature' do
    it 'garde une catégorie de solution dans la catégorie « Catégorie de solution »' do
      brique = vocabulaires(:brique_technique)
      expect(brique.update(categorie: 'usager')).to be(false)
      expect(brique.errors.full_messages).to eq(['Catégorie reste « Catégorie de solution » : ce mot est la catégorie de solutions'])
    end
  end

  describe 'type de solution « API »' do
    let(:type_api) { vocabulaires(:type_api) }

    it 'se renomme mais garde son slug et sa catégorie, dont dépendent les recommandations et les statistiques' do
      expect(type_api.update(nom: 'Interface API')).to be(true)
      expect(type_api.update(slug: 'interface-api', categorie: 'usager')).to be(false)
      expect(type_api.errors.full_messages).to eq(['Slug reste « api » : ce mot repère les solutions de type API',
                                                   'Catégorie reste « Type de solution » : ce mot repère les solutions de type API'])
    end

    it 'ne se supprime pas' do
      expect(type_api.destroy).to be(false)
      expect(type_api.errors.full_messages).to eq(['« API » repère les solutions de type API : il se renomme mais ne se supprime pas.'])
    end
  end

  describe '#libelle' do
    it 'affiche les libellés du site actuel pour les types de simplification, le nom sinon' do
      expect(described_class.new(nom: '💠💠 DLNUF', slug: 'dlnuf').libelle).to eq('Dites-le nous une fois')
      expect(described_class.new(nom: '💠 Accès facile', slug: 'acces-facile').libelle).to eq('Accès facile')
      expect(described_class.new(nom: 'Particuliers', slug: 'particuliers').libelle).to eq('Particuliers')
    end
  end
end
