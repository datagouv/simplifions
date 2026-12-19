require 'rails_helper'

RSpec.describe Recommandation do
  describe '#deplacer_a' do
    let(:demarche) { Demarche.create!(nom: 'Cantine') }

    def recommander(nom, **attributs) = described_class.create!(demarche:, solution: Solution.create!(nom:, categorie: 'api'), **attributs)

    it 'écrit l’ordre des recommandations masquées, parmi celles du même type, la position lue dans le brouillon' do
      une = recommander('Une', niveau: :niveau_2, ordre: 1)
      passee = recommander('Passée en carte', niveau: :niveau_1, ordre: 2, brouillon: { 'visible' => '1', 'niveau' => 'niveau_2', 'ordre' => '2' })
      utile = recommander('Utile', niveau: :niveau_1, ordre: 3)

      une.appliquer_brouillon.deplacer_a(2)

      expect([une.reload.ordre, passee.reload.brouillon['ordre'], utile.reload.ordre]).to eq([2, 1, 3])
    end
  end

  describe '#lien_demande_acces' do
    it 'préfère l’URL de la recommandation à celle de la solution, sans rien y ajouter' do
      demarche = Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics-depot-et-instruction-des-candidatures')
      solution = Solution.create!(nom: 'API Entreprise', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')],
        url_demande_acces: 'https://datapass.api.gouv.fr/demandes/api_entreprise/nouveau')
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1,
        url_demande_acces: 'https://datapass.api.gouv.fr/demandes/api_entreprise/nouveau?use_case=marches_publics')

      expect(reco.lien_demande_acces).to eq('https://datapass.api.gouv.fr/demandes/api_entreprise/nouveau?use_case=marches_publics')
    end

    it 'garde le bouton quand le lien saisi a des espaces autour' do
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine')
      solution = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1, url_demande_acces: ' https://datapass.example/bouquet?use_case=cantine ')

      expect(reco.lien_demande_acces).to eq('https://datapass.example/bouquet?use_case=cantine')
    end

    it 'refuse toute URL qui n’est pas http(s), le contenu Grist étant semi-confiance' do
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine')
      solution = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1, url_demande_acces: 'javascript:alert(1)')

      expect(reco.lien_demande_acces).to be_nil
    end

    it 'refuse une URL imparsable' do
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine')
      solution = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')],
        url_demande_acces: 'https://exa mple.com')
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1)

      expect(reco.lien_demande_acces).to be_nil
    end

    it 'retombe sur l’URL de la solution, sans rien y ajouter' do
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine')
      solution = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')],
        url_demande_acces: 'https://datapass.example/bouquet')
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1)

      expect(reco.lien_demande_acces).to eq('https://datapass.example/bouquet')
    end
  end

  describe '#moyens_acces' do
    it 'groups by categorie the visible in-production integrators of the target and its exposed solutions, scoped to the demarche' do
      cantine = Demarche.create!(nom: 'Cantine à 1€')
      autre_demarche = Demarche.create!(nom: 'Autre démarche')

      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      logiciel = Solution.create!(nom: 'Logiciel cantine', slug: 'logiciel-cantine', categorie: 'logiciel_metier_cle_en_main', visible: true)
      portail = Solution.create!(nom: 'Portail agents', slug: 'portail-agents', categorie: 'site_de_consultation', visible: true)
      prospect = Solution.create!(nom: 'Éditeur en prospection', slug: 'editeur-en-prospection', categorie: 'logiciel_metier_cle_en_main', visible: true)
      hors_demarche = Solution.create!(nom: 'Éditeur hors démarche', slug: 'editeur-hors-demarche', categorie: 'logiciel_metier_cle_en_main', visible: true)
      brouillon = Solution.create!(nom: 'Éditeur non visible', categorie: 'logiciel_metier_cle_en_main')

      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')
      reco = described_class.create!(demarche: cantine, solution: bouquet, niveau: :niveau_2)
      described_class.create!(demarche: autre_demarche, solution: bouquet, niveau: :niveau_2)
      [cantine, autre_demarche].each { described_class.create!(demarche: it, solution: api_qf, niveau: :niveau_1) }
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])
      cocher_avant_la_regle(cantine, Integration.create!(integratrice: portail, integree: bouquet, type_integration: 'consomme',
        statut: '✅ en production'))
      Integration.create!(integratrice: prospect, integree: api_qf, type_integration: 'consomme',
        statut: '💡 en prospection', demarches: [cantine])
      Integration.create!(integratrice: hors_demarche, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [autre_demarche])
      Integration.create!(integratrice: brouillon, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])

      expect(reco.moyens_acces).to eq(
        'logiciel_metier_cle_en_main' => [logiciel],
        'site_de_consultation' => [portail]
      )
    end

    it 'trie les intégratrices par nom, comme le site actuel' do
      cantine = Demarche.create!(nom: 'Cantine à 1€')
      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      reco = described_class.create!(demarche: cantine, solution: api_qf, niveau: :niveau_2)
      zed, acheteza, editions = ['Zed', 'acheteza', 'Éditions du Sud'].map do |nom|
        Solution.create!(nom:, slug: nom.parameterize, categorie: 'logiciel_metier_cle_en_main', visible: true).tap do |logiciel|
          Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
            statut: '✅ en production', demarches: [cantine])
        end
      end

      expect(reco.moyens_acces['logiciel_metier_cle_en_main']).to eq([acheteza, editions, zed])
    end

    it 'place d’abord les intégratrices qui intègrent le plus de données de cette recommandation, puis par nom' do
      cantine = Demarche.create!(nom: 'Cantine à 1€')
      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf, api_statut = ['API Quotient familial', 'API Statut étudiant'].map do |nom|
        Solution.create!(nom:, categorie: 'api').tap do |api|
          Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
          described_class.create!(demarche: cantine, solution: api, niveau: :niveau_1)
        end
      end
      api_hors_reco = Solution.create!(nom: 'API Hors recommandation', categorie: 'api')
      described_class.create!(demarche: cantine, solution: api_hors_reco, niveau: :niveau_2)
      reco = described_class.create!(demarche: cantine, solution: bouquet, niveau: :niveau_2)
      integrations = { 'Acheteza' => [api_qf], 'Zed' => [api_qf, api_statut], 'Berger' => [api_qf, api_hors_reco],
                       'Éditions du Sud' => [api_statut] }
      logiciels = integrations.to_h do |nom, apis|
        logiciel = Solution.create!(nom:, slug: nom.parameterize, categorie: 'logiciel_metier_cle_en_main', visible: true)
        apis.each do |api|
          Integration.create!(integratrice: logiciel, integree: api, type_integration: 'consomme',
            statut: '✅ en production', demarches: [cantine])
        end
        [nom, logiciel]
      end

      expect(reco.moyens_acces['logiciel_metier_cle_en_main'])
        .to eq(logiciels.values_at('Zed', 'Acheteza', 'Berger', 'Éditions du Sud'))
    end
  end

  describe '#couvertures' do
    it 'compte par intégratrice les données utiles intégrées en production et cochées pour la démarche' do
      cantine = Demarche.create!(nom: 'Cantine à 1€')
      autre_demarche = Demarche.create!(nom: 'Autre démarche')
      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      api_statut = Solution.create!(nom: 'API Statut étudiant', categorie: 'api')
      api_extra = Solution.create!(nom: 'API Extra', categorie: 'api')
      [api_qf, api_statut, api_extra].each do |api|
        Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
      end
      described_class.create!(demarche: cantine, solution: api_qf, niveau: :niveau_1)
      described_class.create!(demarche: cantine, solution: api_statut, niveau: :niveau_1)
      described_class.create!(demarche: autre_demarche, solution: api_statut, niveau: :niveau_1)
      described_class.create!(demarche: cantine, solution: api_extra, niveau: :niveau_2)
      reco = described_class.create!(demarche: cantine, solution: bouquet, niveau: :niveau_2)
      described_class.create!(demarche: autre_demarche, solution: bouquet, niveau: :niveau_2)

      logiciel = Solution.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true)
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])
      Integration.create!(integratrice: logiciel, integree: api_statut, type_integration: 'consomme',
        statut: '✅ en production', demarches: [autre_demarche])
      Integration.create!(integratrice: logiciel, integree: api_extra, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])
      portail = Solution.create!(nom: 'Portail agents', slug: 'portail-agents-2', categorie: 'site_de_consultation', visible: true)
      Integration.create!(integratrice: portail, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])
      Integration.create!(integratrice: portail, integree: api_statut, type_integration: 'consomme',
        statut: '⚙️ en développement', demarches: [cantine])
      hors_utiles = Solution.create!(nom: 'Portail extra', slug: 'portail-extra', categorie: 'site_de_consultation', visible: true)
      Integration.create!(integratrice: hors_utiles, integree: api_extra, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])

      expect(reco.couvertures).to eq(logiciel.id => [1, 2], portail.id => [1, 2], hors_utiles.id => [0, 2])
      expect(reco.integrees).to match(logiciel.id => [api_qf.id], portail.id => [api_qf.id])
    end

    it 'est vide sans donnée utile attendue' do
      demarche = Demarche.create!(nom: 'Cantine')
      bouquet = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])

      expect(described_class.create!(demarche:, solution: bouquet, niveau: :niveau_2).couvertures).to eq({})
    end

    it 'est vide pour un bouquet qui n’expose aucune API, même intégré' do
      demarche = Demarche.create!(nom: 'Authentification d’un particulier')
      nc_connect = Solution.create!(nom: 'NC Connect', categorie: 'brique_logicielle',
        organisations: [Organisation.create!(nom: 'Nouvelle-Calédonie', public_ou_prive: 'Public')])
      logiciel = Solution.create!(nom: 'CIVIL Enfance', slug: 'civil-enfance', categorie: 'logiciel_metier_cle_en_main', visible: true)
      reco = described_class.create!(demarche:, solution: nc_connect, niveau: :niveau_2)
      Integration.create!(integratrice: logiciel, integree: nc_connect, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])

      expect(reco.solutions_integratrices).to eq([logiciel])
      expect(reco.couvertures).to eq({})
    end

    it 'compte une API recommandée seule pour sa propre donnée utile' do
      demarche = Demarche.create!(nom: 'Marchés publics')
      bodacc = Solution.create!(nom: 'API BODACC', categorie: 'api')
      logiciel = Solution.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true)
      reco = described_class.create!(demarche:, solution: bodacc, niveau: :niveau_2)
      Integration.create!(integratrice: logiciel, integree: bodacc, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])

      expect(reco.couvertures).to eq(logiciel.id => [1, 1])
    end
  end

  it 'exige un type de recommandation' do
    reco = described_class.new(demarche: Demarche.create!(nom: 'Cantine'), solution: Solution.create!(nom: 'API QF', categorie: 'api'))

    expect(reco).not_to be_valid
    expect(reco.errors).to be_added(:niveau, :blank)
  end

  describe 'contrainte politique' do
    it 'refuses a recommandation putting a privately-operated solution forward, when deducible' do
      demarche = Demarche.create!(nom: 'Démarche')
      privee = Solution.create!(nom: 'Acheteza',
        organisations: [Organisation.create!(nom: 'Éditeur SAS', public_ou_prive: 'Privé')])
      publique = Solution.create!(nom: 'Bouquet API Particulier',
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      sans_operateur = Solution.create!(nom: 'API Quotient familial', categorie: 'api')

      expect(described_class.new(demarche:, solution: privee)).not_to be_valid
      expect(described_class.new(demarche:, solution: publique, niveau: :niveau_2)).to be_valid
      expect(described_class.new(demarche:, solution: sans_operateur, niveau: :niveau_1)).to be_valid
    end
  end

  describe '.visibles' do
    it 'returns only visible recommandations' do
      demarche = Demarche.create!(nom: 'Démarche')
      visible = described_class.create!(demarche:, solution: Solution.create!(nom: 'Publiée', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')]), niveau: :niveau_2, visible: true)
      described_class.create!(demarche:, solution: Solution.create!(nom: 'Brouillon', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')]), niveau: :niveau_2, visible: false)

      expect(described_class.visibles).to contain_exactly(visible)
    end
  end

  describe 'brouillon' do
    let(:demarche) { Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true) }
    let(:solution) { Solution.create!(nom: 'Bouquet', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')]) }

    def en_base(reco) = described_class.find(reco.id)

    it 'garde Enregistrer d’une recommandation publiée à part' do
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1, description: 'Avant', visible: true)

      expect(reco.enregistrer('description' => 'Après')).to be(true)
      expect(en_base(reco).slice(:description, :visible)).to eq('description' => 'Avant', 'visible' => true)
      expect(en_base(reco).brouillon).to include('description' => 'Après')
    end

    it 'écrit directement une recommandation masquée' do
      reco = described_class.create!(demarche:, solution:, niveau: :niveau_1, description: 'Avant')

      reco.enregistrer('description' => 'Après')
      expect(en_base(reco).slice(:description, :visible, :brouillon)).to eq('description' => 'Après', 'visible' => false, 'brouillon' => nil)
    end

    it 'crée masquée, à publier avec elle, une recommandation enregistrée sur une démarche publiée' do
      reco = described_class.new
      expect(reco.enregistrer('demarche_id' => demarche.id.to_s, 'solution_id' => solution.id.to_s, 'niveau' => 'niveau_1', 'description' => 'Nouvelle')).to be(true)

      expect(en_base(reco).slice(:description, :visible)).to eq('description' => 'Nouvelle', 'visible' => false)
      expect(en_base(reco).brouillon).to include('visible' => '1')
    end

    it 'garde en brouillon les modifications d’une recommandation à publier, et la publie seule sur son Publier' do
      reco = described_class.new
      reco.enregistrer('demarche_id' => demarche.id, 'solution_id' => solution.id, 'niveau' => 'niveau_2')

      en_base(reco).enregistrer('description' => 'Complétée')
      expect(en_base(reco).slice(:description, :visible)).to eq('description' => nil, 'visible' => false)
      expect(en_base(reco).brouillon).to include('visible' => '1', 'description' => 'Complétée')

      en_base(reco).enregistrer('visible' => '1')
      expect(en_base(reco).slice(:description, :visible, :brouillon)).to eq('description' => 'Complétée', 'visible' => true, 'brouillon' => nil)
    end

    it 'garde hors des données utiles publiées une recommandation qui attend la démarche' do
      api_qf, api_statut = ['API QF', 'API Statut'].map { Solution.create!(nom: it, categorie: 'api') }
      bouquet = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      [api_qf, api_statut].each { Integration.create!(integratrice: bouquet, integree: it, type_integration: 'expose') }
      mise_en_avant = described_class.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true)
      described_class.create!(demarche:, solution: api_qf, niveau: :niveau_1)
      described_class.new.enregistrer('demarche_id' => demarche.id, 'solution_id' => api_statut.id, 'niveau' => 'niveau_1')

      expect(mise_en_avant.apis_utiles.map(&:solution)).to eq([api_qf])
      logiciel = Solution.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true)
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      expect(Solution.find(bouquet.id).couvertures[logiciel.id]).to eq(demarche => [1, 1])
    end

    it 'publie aussitôt une nouvelle recommandation créée avec Publier' do
      publiee = described_class.new
      publiee.enregistrer('demarche_id' => demarche.id, 'solution_id' => solution.id, 'niveau' => 'niveau_2', 'visible' => '1')

      expect(en_base(publiee).slice(:visible, :brouillon)).to eq('visible' => true, 'brouillon' => nil)
    end

    it 'fait attendre la publication de sa démarche, même masquée, à une nouvelle recommandation ou donnée utile' do
      masquee = Demarche.create!(nom: 'Aides')
      nouvelles = %w[niveau_1 niveau_2].map do |niveau|
        described_class.new.tap { it.enregistrer('demarche_id' => masquee.id, 'solution_id' => Solution.create!(nom: niveau, categorie: 'api').id, 'niveau' => niveau) }
      end

      expect(nouvelles.map { en_base(it) }).to all(have_attributes(visible: false, brouillon: include('visible' => '1')))
    end
  end
end
