require 'rails_helper'

RSpec.describe Integration do
  let(:bouquet) { Solution.create!(nom: 'Bouquet') }
  let(:api) { Solution.create!(nom: 'API', categorie: 'api') }

  describe '.en_production' do
    it 'keeps only integrations with the production status' do
      en_prod = described_class.create!(integratrice: bouquet, integree: api, type_integration: 'consomme',
        statut: '✅ en production')
      described_class.create!(integratrice: bouquet, integree: Solution.create!(nom: 'Autre API', categorie: 'api'),
        type_integration: 'consomme', statut: '💡 en prospection')

      expect(described_class.en_production).to contain_exactly(en_prod)
    end
  end

  it 'nomme ses éditeurs par le nom et le nom long des organisations de l’intégratrice' do
    bouquet.organisations = [Organisation.create!(nom: 'Arpège', nom_long: 'Arpège SAS'), Organisation.create!(nom: 'Familea')]
    integration = described_class.new(integratrice: bouquet, integree: api, type_integration: 'consomme')

    expect(integration.noms_des_editeurs).to eq(['Arpège', 'Arpège SAS', 'Familea'])
  end

  it 'rejects unknown integration types' do
    expect {
      described_class.new(type_integration: 'transporte')
    }.to raise_error(ArgumentError)
  end

  describe 'statut' do
    let(:integration) { described_class.new(integratrice: bouquet, integree: api, type_integration: 'consomme') }

    it 'accepte les statuts Grist et le vide, refuse une saisie hors liste' do
      expect(described_class::STATUTS).to include('🚧 Intéressé si évolution')
      [nil, '', *described_class::STATUTS].each do |statut|
        expect(integration.tap { it.statut = statut }).to be_valid
      end
      integration.statut = 'en production'
      expect(integration).not_to be_valid
      expect(integration.errors.full_messages).to eq(['Statut de l’intégration doit être choisi dans la liste'])
    end
  end

  it 'enregistre sans statut une API fournie, pour qu’elle ne compte jamais comme intégrée' do
    fournie = described_class.create!(integratrice: bouquet, integree: api, type_integration: 'expose', statut: described_class::STATUT_EN_PRODUCTION)
    expect(fournie.reload.statut).to be_nil

    fournie.update!(type_integration: 'consomme', statut: described_class::STATUT_EN_PRODUCTION)
    expect(fournie.reload.statut).to eq(described_class::STATUT_EN_PRODUCTION)
  end

  it 'refuse qu’une solution s’intègre elle-même' do
    integration = described_class.new(integratrice: bouquet, integree: bouquet, type_integration: 'consomme')
    expect(integration).not_to be_valid
    expect(integration.errors.full_messages).to eq(['Une solution ne peut pas s’intégrer elle-même'])
  end

  describe 'catégorie des deux côtés' do
    it 'refuse qu’une API, un jeu de données ou un système d’information source intègre ou fournisse' do
      logiciel = Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main')
      %w[consomme expose].each do |type_integration|
        ligne = described_class.new(integratrice: api, integree: logiciel, type_integration:).tap(&:validate)
        expect(ligne.errors.full_messages).to include('Seule une brique, un logiciel ou un portail intègre ou fournit une API')
      end
    end

    it 'refuse qu’une solution en fournisse une autre qui n’est ni API, ni jeu de données, ni système d’information source' do
      logiciel = Solution.create!(nom: 'Achat solution', categorie: 'logiciel_metier_cle_en_main')
      ligne = described_class.new(integratrice: bouquet, integree: logiciel, type_integration: 'expose').tap(&:validate)

      expect(ligne.errors.full_messages).to eq(['Seule une API, un jeu de données ou un système d’information source est fourni'])
      expect(described_class.new(integratrice: bouquet, integree: logiciel, type_integration: 'consomme')).to be_valid
    end
  end

  describe 'une même intégration une seule fois' do
    before { described_class.create!(integratrice: bouquet, integree: api, type_integration: 'consomme') }

    it 'refuse que la solution intègre deux fois la même API' do
      doublon = described_class.new(integratrice: bouquet, integree: api, type_integration: 'consomme')

      expect(doublon).not_to be_valid
      expect(doublon.errors.full_messages).to eq(['Déjà dans la liste : une solution n’intègre ou ne fournit qu’une fois la même solution, API ou jeu de données'])
    end

    it 'refuse que la solution fournisse une API qu’elle intègre déjà, en nommant l’onglet où elle se trouve' do
      fournie = described_class.new(integratrice: bouquet, integree: api, type_integration: 'expose').tap(&:validate)

      expect(fournie.errors.full_messages).to eq(['Déjà dans la liste des API et données intégrées : une solution n’intègre ou ne fournit qu’une fois la même solution, API ou jeu de données'])
    end

    it 'refuse que la solution intègre une API qu’elle fournit déjà, en nommant l’onglet où elle se trouve' do
      autre_api = Solution.create!(nom: 'API Impôt', categorie: 'api')
      described_class.create!(integratrice: bouquet, integree: autre_api, type_integration: 'expose')
      integree = described_class.new(integratrice: bouquet, integree: autre_api, type_integration: 'consomme').tap(&:validate)

      expect(integree.errors.full_messages).to eq(['Déjà dans la liste des API et données fournies : une solution n’intègre ou ne fournit qu’une fois la même solution, API ou jeu de données'])
    end

    it 'garde en base une seule ligne quand deux ajouts simultanés passent tous deux la validation' do
      doublon = described_class.new(integratrice: bouquet, integree: api, type_integration: 'consomme')
      described_class.connection.execute('SET CONSTRAINTS integrations_une_seule_fois IMMEDIATE')

      expect { doublon.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it 'dit « Déjà dans la liste » au second de deux ajouts simultanés, refusé par la base' do
      second = described_class.new(integratrice: bouquet, integree: api, type_integration: 'consomme')
      allow(second).to receive(:une_seule_fois_sur_la_fiche)
      described_class.connection.execute('SET CONSTRAINTS integrations_une_seule_fois IMMEDIATE')

      expect(second.ajouter(fiche: nil)).to be(false)
      expect(second).to be_new_record
      expect(second.errors.full_messages).to eq(['Déjà dans la liste : une solution n’intègre ou ne fournit qu’une fois la même solution, API ou jeu de données'])
    end
  end

  describe 'redistribution' do
    let(:quotient_familial) { Solution.create!(nom: 'API Particulier · QF', categorie: 'api') }
    let(:si_caf) { Solution.create!(nom: 'SI CAF', categorie: 'systeme_source') }

    def redistribution(api, source) = described_class.new(integratrice: api, integree: source, type_integration: 'redistribue')

    it 'laisse une API redistribuer plusieurs SI sources, comme le QF le SI CAF et le SI MSA' do
      described_class.create!(integratrice: quotient_familial, integree: si_caf, type_integration: 'redistribue')
      si_msa = Solution.create!(nom: 'SI MSA', categorie: 'systeme_source')

      expect(redistribution(quotient_familial, si_msa)).to be_valid
    end

    it 'laisse une API redistribuer une autre API, comme l’endpoint Sirene de l’API Entreprise l’API Sirene de l’Insee' do
      sirene_insee = Solution.create!(nom: 'API Sirene (Insee)', categorie: 'api')

      expect(redistribution(api, sirene_insee)).to be_valid
    end

    it 'refuse qu’un logiciel redistribue, ou qu’une brique soit redistribuée' do
      logiciel = Solution.create!(nom: 'CDAP', categorie: 'site_de_consultation')
      brique = Solution.create!(nom: 'Pass marché', categorie: 'brique_logicielle')

      expect(redistribution(logiciel, si_caf).tap(&:validate).errors.full_messages).to eq(['Seule une API ou un jeu de données redistribue une source'])
      expect(redistribution(quotient_familial, brique).tap(&:validate).errors.full_messages).to eq(['La source redistribuée est une API, un jeu de données ou un système d’information source'])
    end

    it 'refuse une boucle, qui ferait tourner le calcul sans fin' do
      described_class.create!(integratrice: quotient_familial, integree: api, type_integration: 'redistribue')
      described_class.create!(integratrice: api, integree: si_caf, type_integration: 'redistribue')
      si_caf.update!(categorie: 'api')

      expect(redistribution(si_caf, quotient_familial).tap(&:validate).errors.full_messages).to eq(['Boucle refusée : « API Particulier · QF » redistribue déjà « SI CAF », directement ou non'])
    end

    it 'refuse un statut, qu’on ne la prenne pas pour une intégration en production' do
      redistribution = redistribution(quotient_familial, si_caf).tap { it.statut = Integration::STATUT_EN_PRODUCTION }

      expect(redistribution.tap(&:validate).errors.full_messages).to eq(['Une source redistribuée n’a pas de statut'])
    end
  end

  describe '#libelle' do
    it 'nomme la paire et le sens de l’intégration' do
      integration = described_class.new(integratrice: Solution.new(nom: 'Bouquet'), integree: Solution.new(nom: 'API QF', categorie: 'api'), type_integration: 'consomme')
      expect(integration.libelle).to eq('Bouquet → API QF (API) (l’utilise)')
    end
  end

  describe 'démarches où l’API compte dans le score' do
    let(:api_entreprise) do
      Solution.create!(nom: 'Bouquet API Entreprise', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
    end
    let(:qualibat) { Solution.create!(nom: 'API Certification Qualibat', categorie: 'api') }
    let(:sirene) { Solution.create!(nom: 'API Sirene', categorie: 'api') }
    let(:annuaire) { Solution.create!(nom: 'Annuaire des entreprises', categorie: 'site_de_consultation') }
    let(:integration) { described_class.create!(integratrice: annuaire, integree: qualibat, type_integration: 'consomme') }

    def demarche_avec_la_carte(nom, utiles:)
      Demarche.create!(nom:).tap do |demarche|
        Recommandation.create!(demarche:, solution: api_entreprise, niveau: :niveau_2)
        utiles.each { Recommandation.create!(demarche:, solution: it, niveau: :niveau_1) }
      end
    end

    before { [qualibat, sirene].each { described_class.create!(integratrice: api_entreprise, integree: it, type_integration: 'expose') } }

    it 'ne propose pas la démarche dont aucune carte ne compte l’API, même si elle la recommande' do
      premier_contact = demarche_avec_la_carte('Premier point de contact', utiles: [sirene])
      Recommandation.create!(demarche: premier_contact, solution: qualibat, niveau: :niveau_1, brouillon: { 'visible' => '1' })

      expect(integration.demarches_autorisees).to be_empty
      expect(integration.autorisee_pour?(premier_contact)).to be(false)
    end

    it 'propose la démarche dont une carte attend l’API comme donnée utile' do
      marches = demarche_avec_la_carte('Marchés publics', utiles: [sirene, qualibat])

      expect(integration.demarches_autorisees).to contain_exactly(marches)
      expect(integration.autorisee_pour?(marches)).to be(true)
    end

    it 'propose la démarche dont une donnée utile est de même source que l’API' do
      si_qualibat = Solution.create!(nom: 'SI Qualibat', categorie: 'systeme_source')
      autre_api = Solution.create!(nom: 'API Qualifications', categorie: 'api')
      [qualibat, autre_api].each { described_class.create!(integratrice: it, integree: si_qualibat, type_integration: 'redistribue') }
      described_class.create!(integratrice: api_entreprise, integree: autre_api, type_integration: 'expose')
      marches = demarche_avec_la_carte('Marchés publics', utiles: [autre_api])

      expect(integration.demarches_autorisees).to contain_exactly(marches)
    end

    it 'ne propose pas la démarche dont la carte est la solution intégrée : la carte ne compte que ses données utiles' do
      demarche_avec_la_carte('Marchés publics', utiles: [sirene])
      du_bouquet = described_class.create!(integratrice: annuaire, integree: api_entreprise, type_integration: 'consomme')

      expect(du_bouquet.demarches_autorisees).to be_empty
    end
  end

  describe 'démarches de l’intégration' do
    let(:cantine) { Demarche.create!(nom: 'Cantine à 1€') }
    let(:fraude) { Demarche.create!(nom: 'Lutte contre la fraude') }
    let(:integration) { described_class.create!(integratrice: bouquet, integree: api, type_integration: 'consomme') }

    before do
      Recommandation.create!(demarche: cantine, solution: api, niveau: :niveau_2, visible: false)
      Recommandation.create!(demarche: fraude, solution: Solution.create!(nom: 'API IBAN', categorie: 'api'), niveau: :niveau_2)
    end

    it 'se limitent à celles qui recommandent l’API intégrée, visible ou non' do
      expect(integration.demarches_autorisees).to contain_exactly(cantine)
    end

    it 'refuse une démarche hors règle : seule la démarche autorisée est écrite' do
      integration.demarche_ids = [cantine.id, fraude.id]

      expect(integration.reload.demarches).to contain_exactly(cantine)
      expect(integration).not_to be_valid
      expect(integration.errors.full_messages)
        .to eq(['Aucune carte de la démarche « Lutte contre la fraude » ne compte l’API ou le jeu de données intégré'])
    end

    it 'revérifie les démarches gardées quand l’API change' do
      integration.update!(demarches: [cantine])
      integration.integree = fraude.recommandations.first.solution

      expect(integration).not_to be_valid
      expect(integration.errors.full_messages)
        .to eq(['Aucune carte de la démarche « Cantine à 1€ » ne compte l’API ou le jeu de données intégré'])
    end

    it 'refuse aussi une démarche hors règle à la création' do
      nouvelle = described_class.new(integratrice: bouquet, integree: api, type_integration: 'consomme',
        demarche_ids: [fraude.id])

      expect(nouvelle.save).to be(false)
      expect(described_class.count).to eq(0)
    end

    it 'refuse l’intégration hors règle depuis la démarche' do
      fraude.update(integration_ids: [integration.id])

      expect(fraude.reload.integrations).to be_empty
      expect(fraude.errors.full_messages)
        .to eq(["L’intégration « #{integration.libelle} » porte sur une API ou un jeu de données qu’aucune carte de la démarche ne compte"])
    end
  end

  describe '#deplacer_a' do
    let(:noms) { ['API Alpha', 'API Beta', 'API Gamma', 'API Delta'] }
    let!(:fournies) do
      noms.zip([2, nil, 1, nil]).map do |nom, ordre|
        described_class.create!(integratrice: bouquet, integree: Solution.create!(nom:, categorie: 'api'),
          type_integration: 'expose', ordre:)
      end
    end
    let(:alpha) { fournies[0] }
    let(:delta) { fournies[3] }

    def ordre_public = bouquet.api_fournies_dans_l_ordre.map(&:nom)

    it 'part de l’ordre public et renumérote les API fournies de 1 à n' do
      expect(ordre_public).to eq(['API Gamma', 'API Alpha', 'API Beta', 'API Delta'])

      expect(delta.deplacer_a(1)).to be(true)

      expect(ordre_public).to eq(['API Delta', 'API Gamma', 'API Alpha', 'API Beta'])
      expect(fournies.map { it.reload.ordre }).to eq([3, 4, 2, 1])
    end

    it 'garde la position dans les bornes de la liste' do
      alpha.deplacer_a(99)
      expect(ordre_public.last).to eq('API Alpha')

      alpha.deplacer_a(0)
      expect(ordre_public.first).to eq('API Alpha')
    end

    it 'ne touche pas aux intégrations de la solution ni aux API fournies par une autre' do
      integree = described_class.create!(integratrice: bouquet, integree: api, type_integration: 'consomme', ordre: 7)
      autre = described_class.create!(integratrice: Solution.create!(nom: 'Autre'), integree: api, type_integration: 'expose', ordre: 5)

      delta.deplacer_a(1)

      expect([integree.reload.ordre, autre.reload.ordre]).to eq([7, 5])
    end

    it 'n’écrit, et ne versionne, que les lignes dont le rang change' do
      fournies.each.with_index(1) { |fournie, rang| fournie.update!(ordre: rang) }

      expect { fournies[2].deplacer_a(4) }.to change(PaperTrail::Version, :count).by(2)
      expect(fournies.map { it.reload.ordre }).to eq([1, 2, 4, 3])
    end

    it 'refuse de ranger une API intégrée' do
      integree = described_class.create!(integratrice: bouquet, integree: api, type_integration: 'consomme')

      expect(integree.deplacer_a(1)).to be(false)
      expect(integree.errors.full_messages).to eq(['Seule une API ou un jeu de données fourni se range'])
      expect(fournies.map { it.reload.ordre }).to eq([2, nil, 1, nil])
    end
  end
end
