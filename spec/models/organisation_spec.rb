require 'rails_helper'

RSpec.describe Organisation do
  it 'accepte « Public », « Privé » et le vide, refuse une autre casse' do
    [nil, '', 'Public', 'Privé'].each do |valeur|
      expect(described_class.new(nom: 'DINUM', public_ou_prive: valeur)).to be_valid
    end
    organisation = described_class.new(nom: 'DINUM', public_ou_prive: 'public')
    expect(organisation).not_to be_valid
    expect(organisation.errors.full_messages).to eq(['Public ou privé doit être choisi dans la liste'])
  end

  describe '#solutions_rendues_privees' do
    let(:dinum) { described_class.create!(nom: 'DINUM', public_ou_prive: 'Public') }
    let(:seule) { Solution.create!(nom: 'Seule', organisations: [dinum]) }
    let(:partagee) { Solution.create!(nom: 'Partagée', organisations: [dinum, described_class.create!(nom: 'ANCT', public_ou_prive: 'Public')]) }
    let(:avec_prive) { Solution.create!(nom: 'Avec privé', organisations: [dinum, described_class.create!(nom: 'Éditeur', public_ou_prive: 'Privé')]) }
    let(:api) { Solution.create!(nom: 'API QF', categorie: 'api', organisations: [dinum]) }
    let(:api_avec_page) { Solution.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true, organisations: [dinum]) }
    let(:api_avec_prive) { Solution.create!(nom: 'API PS', categorie: 'api', a_une_fiche: true, organisations: [dinum, described_class.create!(nom: 'SAS', public_ou_prive: 'Privé')]) }

    it 'donne les solutions avec page dont elle est le seul opérateur public, les API seulement quand il leur reste un opérateur privé' do
      [seule, partagee, avec_prive, api, api_avec_page, api_avec_prive]
      expect(dinum.solutions_rendues_privees).to contain_exactly(seule, avec_prive, api_avec_prive)
    end

    it 'ne rend rien privé quand elle n’est pas publique' do
      editeur = described_class.create!(nom: 'Éditeur', public_ou_prive: 'Privé')
      Solution.create!(nom: 'Logiciel', organisations: [editeur])
      expect(editeur.solutions_rendues_privees).to be_empty
    end
  end

  it 'refuse dans l’admin de rendre privée une solution recommandée, pas à l’import' do
    dinum = described_class.create!(nom: 'DINUM', public_ou_prive: 'Public')
    sfip = Solution.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true, organisations: [dinum])
    Recommandation.create!(demarche: Demarche.create!(nom: 'Cantine'), solution: sfip, niveau: :niveau_1)

    expect(dinum.enregistrer(public_ou_prive: 'Privé')).to be(false)
    expect(dinum.reload.public_ou_prive).to eq('Public')
    expect(dinum.update(public_ou_prive: 'Privé')).to be(true)
  end
end
