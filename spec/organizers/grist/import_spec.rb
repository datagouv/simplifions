require 'rails_helper'

RSpec.describe Grist::Import do
  subject(:result) { described_class.call }

  before { stub_grist_tables }

  it { is_expected.to be_a_success }

  it 'imports the whole catalogue' do
    result
    expect(Demarche.count).to eq(2)
    expect(Solution.count).to eq(26)
    expect(Vocabulaire.count).to eq(9 + 3 + 4)
    expect(TypeActeur.count).to eq(5)
    expect(Organisation.count).to eq(4)
    expect(Recommandation.count).to eq(12)
    expect(Integration.count).to eq(20)
  end

  it 'keeps the « Catégorie de solution » words Grist does not know, without reporting them as deleted' do
    result
    expect(Vocabulaire.categorie_solution.where(grist_id: nil).pluck(:nature)).to contain_exactly('api', 'base_de_donnees', 'systeme_source')
    expect(result.report[:notes].grep(/\AVocabulaire :/)).to be_empty
  end

  it 'donne à une catégorie de solution venue du Grist la nature de son nom, pour qu’une solution s’affiche avec sa catégorie' do
    Vocabulaire.categorie_solution.where.not(grist_id: nil).delete_all
    result
    expect(Vocabulaire.find_by!(grist_id: 'Categories_de_solution:2').nature).to eq('logiciel_metier_cle_en_main')
    expect(Vocabulaire.nom_de(Solution.find_by!(grist_id: 'Solutions:32').categorie)).to eq('Logiciel métier')
  end

  it 'keeps the « Type de solution » words and their links to solutions, unknown to Grist' do
    acheteza = Solution.create!(nom: 'Acheteza', grist_id: 'Solutions:32', vocabulaires: [vocabulaires(:type_profil_acheteur)])
    result
    expect(acheteza.reload.types_solution).to eq(['Profil acheteur'])
    expect(Vocabulaire.categorie_type_solution.count).to eq(4)
  end

  it 'imports demarches with their vocabularies, keywords and snapshot slug' do
    result
    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    expect(cantine).to have_attributes(
      nom: 'Tarification cantine scolaire à 1€',
      visible: true,
      slug: 'tarification-cantine-scolaire-a-1eur',
      cree_le: Time.zone.parse('2025-09-29T12:14:26.813Z')
    )
    expect(cantine.mots_clefs).to include('cantine', 'repas')
    expect(cantine.vocabulaires.categorie_usager.pluck(:nom)).to contain_exactly('Particuliers')
    expect(cantine.types_acteurs.pluck(:nom)).to contain_exactly('Communes et groupements de communes')
    expect(cantine.types_acteurs.first.slugs).to eq(%w[communes tout-collectivites-territoires tout-acteurs-publics])
    expect(cantine.vocabulaires.categorie_type_simplification.pluck(:slug)).to contain_exactly('dlnuf')
    expect(cantine.vocabulaires.categorie_solution.pluck(:slug)).to contain_exactly('brique-technique', 'logiciel-metier')
    expect(cantine.modifie_le).to be_present
  end

  it 'falls back to a parameterized slug for records outside the topics snapshot' do
    result
    eau = Demarche.find_by!(grist_id: 'Cas_d_usages:6')
    expect(eau).to have_attributes(visible: false, slug: 'tarification-sociale-de-l-eau-potable', cree_le: nil)
  end

  it 'recalcule un slug saisi hors format avant sa validation plutôt que de purger la démarche' do
    Demarche.new(nom: 'Cantine', grist_id: 'Cas_d_usages:8', slug: 'Aides publiques').save!(validate: false)

    result
    expect(Demarche.find_by!(grist_id: 'Cas_d_usages:8').slug).to eq('tarification-cantine-scolaire-a-1eur')
  end

  it 'garde le title SEO saisi dans l’admin, que le Grist ne porte pas' do
    result
    Demarche.find_by!(grist_id: 'Cas_d_usages:8').update!(titre_seo: 'Cantine à 1 € selon le quotient familial')
    Solution.find_by!(grist_id: 'Solutions:8').update!(titre_seo: 'FranceConnect pour les collectivités')

    described_class.call

    expect(Demarche.find_by!(grist_id: 'Cas_d_usages:8').titre_seo).to eq('Cantine à 1 € selon le quotient familial')
    expect(Solution.find_by!(grist_id: 'Solutions:8').titre_seo).to eq('FranceConnect pour les collectivités')
  end

  it 'garde une ligne dont une valeur Grist sort de la liste, champ vidé et noté, sans la purger' do
    result
    integration = Integration.find_by!(grist_id: 'API_et_datasets_integres:2')
    dinum = Organisation.find_by!(grist_id: 'Operateurs:4')
    stub_grist_champ('API_et_datasets_integres', 2, 'Status_de_l_integration', '🛑 abandonné')
    stub_grist_champ('Operateurs', 4, 'Public_ou_prive', 'public')

    relance = described_class.call

    expect(integration.reload.statut).to be_nil
    expect(dinum.reload.public_ou_prive).to be_nil
    expect(relance.report[:quarantine].join).not_to include('API_et_datasets_integres:2', 'Operateurs:4')
    expect(relance.report[:notes]).to include('API_et_datasets_integres:2 — statut « 🛑 abandonné » hors liste, laissé vide',
      'Operateurs:4 — public_ou_prive « public » hors liste, laissé vide')
  end

  it 'remplace les « _ » d’un nom par des tirets plutôt que de mettre la démarche en quarantaine' do
    stub_grist_champ('Cas_d_usages', 6, 'Nom', 'Eau_potable _ sociale_')

    result
    expect(Demarche.find_by!(grist_id: 'Cas_d_usages:6').slug).to eq('eau-potable-sociale')
  end

  it 'unifies Grist Solutions and APIs_et_datasets into solutions with mapped categories' do
    result
    bouquet = Solution.find_by!(grist_id: 'Solutions:1')
    expect(bouquet).to have_attributes(categorie: 'brique_logicielle', slug: 'bouquet-api-particulier', visible: true,
      cree_le: Time.zone.parse('2025-09-29T12:14:33.730Z'))
    expect(bouquet.organisations.pluck(:nom)).to contain_exactly('DINUM')
    expect(bouquet.vocabulaires.categorie_type_simplification).to be_present
    expect(bouquet.vocabulaires.categorie_solution.pluck(:slug)).to eq(['brique-technique'])

    api_qf = Solution.find_by!(grist_id: 'APIs_et_datasets:1')
    expect(api_qf).to have_attributes(categorie: 'api', france_connectee: true, slug: nil)

    expect(Solution.find_by!(grist_id: 'APIs_et_datasets:45').categorie).to eq('base_de_donnees')
    expect(Solution.find_by!(grist_id: 'Solutions:32').categorie).to eq('logiciel_metier_cle_en_main')
  end

  it 'note les slugs d’un fournisseur de services absents des filtres du site, écartés' do
    stub_grist_champ('Fournisseurs_de_services', 1, 'slugs', %w[L communes comunes inconnu])

    expect(result.report[:notes]).to include('Fournisseurs_de_services:1 — slugs hors des filtres du site, écartés : comunes, inconnu')
    expect(result.report[:notes].grep(/slugs hors des filtres/).size).to eq(1)
    expect(TypeActeur.find_by!(grist_id: 'Fournisseurs_de_services:1').slugs).to eq(%w[communes])
  end

  it 'reports unmappable categories instead of guessing' do
    result
    expect(Solution.find_by!(grist_id: 'APIs_et_datasets:51').categorie).to be_nil
    expect(result.report[:notes].join).to include('APIs_et_datasets:51')
    expect(result.report[:notes].join).to include('Solutions:133')
    expect(Solution.find_by!(grist_id: 'Solutions:133').categorie).to eq('brique_logicielle')
  end

  it 'maps fournis to expose integrations and integres to consomme, scoped to demarches' do
    result
    bouquet = Solution.find_by!(grist_id: 'Solutions:1')
    api_qf = Solution.find_by!(grist_id: 'APIs_et_datasets:1')
    expect(bouquet.exposees).to include(api_qf)

    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    consommation = Integration.find_by!(grist_id: 'API_et_datasets_integres:2')
    expect(consommation).to have_attributes(type_integration: 'consomme', statut: '✅ en production')
    expect(consommation.demarches).to contain_exactly(cantine)
  end

  it 'écarte avec une note le lien vers une démarche qui ne recommande pas l’API intégrée, et importe l’intégration sans lui' do
    result
    fc = Integration.find_by!(grist_id: 'API_et_datasets_integres:101')
    expect(fc.demarches.pluck(:grist_id)).to eq(['Cas_d_usages:8'])
    expect(result.report[:notes]).to include(
      "API_et_datasets_integres:101 — démarche « Tarification sociale de l'eau potable » hors des démarches de l’API, écartée"
    )
  end

  it 'écarte avec une note le lien vers une démarche où l’API n’est qu’une donnée utile sans carte, et importe l’intégration sans lui' do
    stub_grist_champ('API_et_datasets_integres', 2, 'Integre_pour_les_cas_d_usages', ['L', 8, 6])

    expect(result.report[:quarantine].join).not_to include('API_et_datasets_integres:2')
    expect(Integration.find_by!(grist_id: 'API_et_datasets_integres:2').demarches.pluck(:grist_id)).to eq(['Cas_d_usages:8'])
    expect(result.report[:notes].join).to include('API_et_datasets_integres:2 — démarche « Tarification sociale')
  end

  it 'garde l’intégration dont l’API change dans le Grist, et écarte ses démarches devenues hors règle' do
    result
    fc = Integration.find_by!(grist_id: 'API_et_datasets_integres:101')
    eau = Demarche.find_by!(grist_id: 'Cas_d_usages:6')
    api_de_l_eau = Solution.find_by!(grist_id: 'APIs_et_datasets:1')
    Integration.where(integratrice: fc.integratrice, integree: api_de_l_eau, type_integration: 'consomme').destroy_all
    fc.update!(integree: api_de_l_eau)
    fc.demarches << eau

    deuxieme = described_class.call
    expect(deuxieme.report[:quarantine].join).not_to include('API_et_datasets_integres:101')
    expect(fc.reload.integree.grist_id).to eq('APIs_et_datasets:59')
    expect(fc.demarches.pluck(:grist_id)).to eq(['Cas_d_usages:8'])
  end

  it 'n’autorise pas un lien par une recommandation absente du Grist, purgée par le même import' do
    result
    eau = Demarche.find_by!(grist_id: 'Cas_d_usages:6')
    Recommandation.create!(demarche: eau, solution: Solution.find_by!(grist_id: 'APIs_et_datasets:59'), niveau: :niveau_1)

    deuxieme = described_class.call
    expect(Integration.find_by!(grist_id: 'API_et_datasets_integres:101').demarches.pluck(:grist_id)).to eq(['Cas_d_usages:8'])
    expect(deuxieme.report[:notes].join).to include('API_et_datasets_integres:101 — démarche « Tarification sociale')
  end

  it 'imports FranceConnect integrations as ordinary consomme rows' do
    result
    fc = Integration.find_by!(grist_id: 'API_et_datasets_integres:101')
    expect(fc.type_integration).to eq('consomme')
    expect(fc.integree.nom).to eq('API FranceConnect')
  end

  it 'resolves the single recommandation target from either Grist column, at niveau 2' do
    result
    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    cibles = cantine.recommandations.niveau_2.map { |reco| reco.solution.grist_id }
    expect(cibles).to contain_exactly('Solutions:1', 'Solutions:8')
  end

  it 'orders niveau 2 recommandations like the Grist sheet, which the current site follows' do
    result
    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    expect(cantine.recommandations.niveau_2.order(:ordre).pluck(:grist_id, :ordre))
      .to eq([['Recommandations:73', 1], ['Recommandations:44', 2]])
  end

  it 'computes the 4-access-means matrix of the cantine recommendation like the current site' do
    result
    reco = Recommandation.find_by!(grist_id: 'Recommandations:44')
    expect(reco.moyens_acces.transform_values { |sols| sols.map(&:nom) }).to eq(
      'brique_logicielle' => ['Formulaire de collecte du quotient familial'],
      'logiciel_metier_cle_en_main' => ['Acheteza']
    )
  end

  it 'merges the utiles table into niveau 1 recommandations, blank ones born from fournis scoping, all published' do
    result
    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    api_qf = Solution.find_by!(grist_id: 'APIs_et_datasets:1')
    reco = Recommandation.find_by!(demarche: cantine, solution: api_qf)
    expect(reco).to have_attributes(niveau: 'niveau_1', ordre: 1, visible: true)
    expect(reco.description).to start_with('Récupérer le quotient familial')

    eau = Demarche.find_by!(grist_id: 'Cas_d_usages:6')
    expect(eau.recommandations.niveau_1.where(description: [nil, ''])).to be_present
    expect(Recommandation.niveau_1.where(visible: false)).to be_empty
  end

  it 'publishes at the next import the niveau 1 recommandations imported hidden before' do
    result
    Recommandation.niveau_1.find_each { it.update!(visible: false) }

    described_class.call

    expect(Recommandation.niveau_1.where(visible: false)).to be_empty
  end

  it 'quarantines orphan rows with a report instead of crashing' do
    result
    quarantine = result.report[:quarantine].join("\n")
    expect(quarantine).to include('API_et_datasets_integres:496')
    expect(quarantine).to include('Recommandations:195')
    expect(quarantine).to include('API_et_datasets_utiles:60')
    expect(quarantine).to include('API_et_datasets_utiles:64')
    expect(Integration.find_by(grist_id: 'API_et_datasets_integres:496')).to be_nil
  end

  it 'prunes rows that disappeared from Grist' do
    result
    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    fantome = Solution.create!(nom: 'Solution disparue', grist_id: 'Solutions:999')
    paire_fantome = Recommandation.create!(demarche: cantine, solution: Solution.find_by!(grist_id: 'APIs_et_datasets:45'), niveau: :niveau_1)

    relance = described_class.call

    expect(Solution.exists?(fantome.id)).to be(false)
    expect(Recommandation.exists?(paire_fantome.id)).to be(false)
    expect(relance.report[:notes].join).to include('Solution')
  end

  it 'fails with a report instead of crashing when Grist is unreachable' do
    stub_request(:get, "#{Grist::FetchTables::DOC_URL}/tables/Solutions/records").to_raise(SocketError)
    expect(result).to be_a_failure
    expect(result.error).to include('Solutions')
  end

  it "refuse de tourner sur un serveur, où il effacerait les fiches créées dans l'admin" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new('production'))
    demarche = Demarche.create!(nom: "Créée dans l'admin")

    expect(result).to be_a_failure
    expect(result.error).to eq("Import Grist refusé hors d'un poste de développement : " \
                               "il effacerait les fiches créées dans l'admin")
    expect(Demarche.all).to contain_exactly(demarche)
    expect(a_request(:get, /#{Regexp.escape(Grist::FetchTables::DOC_URL)}/o)).not_to have_been_made
  end

  it 'refuses to prune a model whose rows were all quarantined this run' do
    result
    operateurs = JSON.parse(Rails.root.join('spec/fixtures/grist/Operateurs.json').read)
    operateurs['records'].each { |record| record['fields']['Name'] = record['fields'].delete('Nom') }
    stub_request(:get, "#{Grist::FetchTables::DOC_URL}/tables/Operateurs/records")
      .to_return(status: 200, body: operateurs.to_json, headers: { 'Content-Type' => 'application/json' })

    relance = described_class.call

    expect(relance).to be_a_failure
    expect(relance.error).to include('Organisation')
    expect(Organisation.count).to eq(4)
  end

  it 'quarantines rows with blank required values instead of crashing' do
    operateurs = JSON.parse(Rails.root.join('spec/fixtures/grist/Operateurs.json').read)
    operateurs['records'] << { 'id' => 999, 'fields' => { 'Nom' => '' } }
    stub_request(:get, "#{Grist::FetchTables::DOC_URL}/tables/Operateurs/records")
      .to_return(status: 200, body: operateurs.to_json, headers: { 'Content-Type' => 'application/json' })

    expect(result).to be_a_success
    expect(result.report[:quarantine].join).to include('Operateurs:999 — La validation a échoué : Nom doit être rempli')
    expect(Organisation.count).to eq(4)
  end

  it 'calcule le slug d’un vocabulaire vide ou hors format et note celui qui reste sans slug' do
    usagers = JSON.parse(Rails.root.join('spec/fixtures/grist/Usagers.json').read)
    usagers['records'] += [{ 'id' => 4, 'fields' => { 'Label' => 'Collectivités', 'slug' => '' } },
                           { 'id' => 5, 'fields' => { 'Label' => 'Élus', 'slug' => 'Élus locaux' } },
                           { 'id' => 6, 'fields' => { 'Label' => '💠', 'slug' => nil } }]
    stub_request(:get, Grist::FetchTables.url('Usagers'))
      .to_return(status: 200, body: usagers.to_json, headers: { 'Content-Type' => 'application/json' })

    expect(result).to be_a_success
    expect(Vocabulaire.where(grist_id: %w[Usagers:4 Usagers:5]).pluck(:slug)).to contain_exactly('collectivites', 'elus')
    expect(result.report[:quarantine].join).to include('Usagers:6 — La validation a échoué : Slug doit être rempli')
    expect(Vocabulaire.exists?(grist_id: 'Usagers:6')).to be(false)
  end

  it 'quarantines a second Grist source claiming an already imported (demarche, solution) pair' do
    recos = JSON.parse(Rails.root.join('spec/fixtures/grist/Recommandations.json').read)
    recos['records'] << { 'id' => 901, 'fields' => {
      'Cas_d_usage' => 8, 'API_ou_datasets_recommandes' => 1, 'Visible_sur_simplifions' => true
    } }
    stub_request(:get, Grist::FetchTables.url('Recommandations'))
      .to_return(status: 200, body: recos.to_json, headers: { 'Content-Type' => 'application/json' })

    expect(result).to be_a_success
    expect(result.report[:quarantine].join).to include('API_et_datasets_utiles:31')

    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    api_qf = Solution.find_by!(grist_id: 'APIs_et_datasets:1')
    paire = Recommandation.find_by!(demarche: cantine, solution: api_qf)
    expect(paire).to have_attributes(grist_id: 'Recommandations:901', niveau: 'niveau_2', description: nil)
  end

  it 'quarantines a recommandation retargeted onto an occupied pair instead of wedging the import' do
    result
    recos = JSON.parse(Rails.root.join('spec/fixtures/grist/Recommandations.json').read)
    reco44 = recos['records'].find { |record| record['id'] == 44 }
    reco44['fields']['Solution_recommandee'] = 0
    reco44['fields']['API_ou_datasets_recommandes'] = 59
    stub_request(:get, Grist::FetchTables.url('Recommandations'))
      .to_return(status: 200, body: recos.to_json, headers: { 'Content-Type' => 'application/json' })

    relance = described_class.call

    expect(relance).to be_a_success
    expect(relance.report[:quarantine].join).to include('Recommandations:44')
  end

  it 'converges in one run when an api with an unmapped type gets its type fixed in Grist' do
    result
    api51 = Solution.find_by!(grist_id: 'APIs_et_datasets:51')
    expect(api51.slug).to be_present

    apis = JSON.parse(Rails.root.join('spec/fixtures/grist/APIs_et_datasets.json').read)
    apis['records'].find { |record| record['id'] == 51 }['fields']['Type'] = 'API'
    stub_request(:get, "#{Grist::FetchTables::DOC_URL}/tables/APIs_et_datasets/records")
      .to_return(status: 200, body: apis.to_json, headers: { 'Content-Type' => 'application/json' })

    relance = described_class.call

    expect(relance).to be_a_success
    expect(api51.reload).to have_attributes(categorie: 'api', slug: nil)
  end

  it 'quarantines a recommandation putting a privately-operated solution forward' do
    recos = JSON.parse(Rails.root.join('spec/fixtures/grist/Recommandations.json').read)
    recos['records'] << { 'id' => 902, 'fields' => {
      'Cas_d_usage' => 8, 'Solution_recommandee' => 32, 'Visible_sur_simplifions' => true
    } }
    stub_request(:get, Grist::FetchTables.url('Recommandations'))
      .to_return(status: 200, body: recos.to_json, headers: { 'Content-Type' => 'application/json' })

    expect(result).to be_a_success
    expect(result.report[:quarantine].join).to include('Recommandations:902')
    expect(Recommandation.find_by(grist_id: 'Recommandations:902')).to be_nil
  end

  it 'adopts a scoping-born recommandation when a real utiles row appears for the same pair' do
    result
    eau = Demarche.find_by!(grist_id: 'Cas_d_usages:6')
    api9 = Solution.find_by!(grist_id: 'APIs_et_datasets:9')
    nee_du_scoping = Recommandation.find_by!(demarche: eau, solution: api9)

    utiles = JSON.parse(Rails.root.join('spec/fixtures/grist/API_et_datasets_utiles.json').read)
    utiles['records'] << { 'id' => 900, 'fields' => {
      'Cas_d_usage' => 6, 'Api_ou_dataset_utile_fourni_par_une_recommandation' => 9,
      'En_quoi_cette_API_ou_dataset_est_utile_pour_ce_cas_d_usage' => 'Nouvelle description', 'Ordre' => 2
    } }
    stub_request(:get, "#{Grist::FetchTables::DOC_URL}/tables/API_et_datasets_utiles/records")
      .to_return(status: 200, body: utiles.to_json, headers: { 'Content-Type' => 'application/json' })

    described_class.call

    expect(nee_du_scoping.reload).to have_attributes(
      grist_id: 'API_et_datasets_utiles:900', description: 'Nouvelle description', ordre: 2, niveau: 'niveau_1'
    )
  end

  it 'garde l’ordre d’une API fournie saisi dans l’admin au rafraîchissement suivant' do
    result
    fournie = Integration.expose.find_by!(integratrice: Solution.find_by!(grist_id: 'Solutions:1'))
    fournie.update!(ordre: 3)

    described_class.call

    expect(fournie.reload.ordre).to eq(3)
  end

  it 'converges when replayed against a locally modified database, without touching slugs' do
    result
    cantine = Demarche.find_by!(grist_id: 'Cas_d_usages:8')
    cantine.update!(nom: 'Renommée à la main', slug: 'slug-custom', cree_le: Time.zone.parse('2020-01-01'))

    expect { described_class.call }.not_to(change do
      [Demarche.count, Solution.count, Integration.count, Recommandation.count, Vocabulaire.count]
    end)

    expect(cantine.reload).to have_attributes(nom: 'Tarification cantine scolaire à 1€', slug: 'slug-custom',
      cree_le: Time.zone.parse('2020-01-01'))
  end

  def stub_grist_champ(table, id, champ, valeur)
    donnees = JSON.parse(Rails.root.join("spec/fixtures/grist/#{table}.json").read)
    donnees['records'].find { it['id'] == id }['fields'][champ] = valeur
    stub_request(:get, Grist::FetchTables.url(table)).to_return(status: 200, body: donnees.to_json,
      headers: { 'Content-Type' => 'application/json' })
  end
end
