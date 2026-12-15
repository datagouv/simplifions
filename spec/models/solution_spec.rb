require 'rails_helper'

RSpec.describe Solution do
  it 'refuse un slug hors format d’URL en disant le format attendu' do
    expect(described_class.new(nom: 'Cantine', slug: 'cantine-scolaire-2')).to be_valid
    ligne = described_class.new(nom: 'Cantine', slug: 'avec espaces/et accents é')
    expect(ligne).not_to be_valid
    expect(ligne.errors.full_messages).to eq(['Slug ne doit contenir que des minuscules sans accent, des chiffres et des tirets'])
  end

  describe 'slug à l’enregistrement' do
    def creer(**attributs) = described_class.create!(categorie: 'logiciel_metier_cle_en_main', **attributs)

    it 'tire le slug du nom d’une solution qui a sa page quand la rédactrice le laisse vide' do
      expect(creer(nom: 'Aide publique', slug: '').slug).to eq('aide-publique')
    end

    it 'garde le slug écrit par la rédactrice' do
      expect(creer(nom: 'Aide publique', slug: 'mon-slug').slug).to eq('mon-slug')
    end

    it 'donne un suffixe au slug déjà pris par une autre solution du même nom' do
      creer(nom: 'Aide publique')

      expect(creer(nom: 'Aide publique').slug).to eq('aide-publique-2')
      expect(creer(nom: 'Aide publique').slug).to eq('aide-publique-3')
    end

    it 'refuse de vider le slug d’une solution visible, dont l’adresse est publiée' do
      solution = creer(nom: 'Aide publique', visible: true)

      expect(solution.update(slug: '')).to be(false)
      expect(solution.errors.of_kind?(:slug, :blank)).to be(true)
    end

    it 'laisse le slug vide quand le nom n’a ni lettre ni chiffre' do
      expect(creer(nom: '!!!').slug).to be_nil
    end

    it 'oublie le slug tiré du nom quand une solution cachée devient une API' do
      solution = creer(nom: 'Aide publique')

      expect(solution.update(categorie: 'api')).to be(true)
      expect(solution.reload.slug).to be_nil
    end

    it 'refuse encore le slug tapé pour une API, et celui d’une solution visible qui devient une API' do
      expect(described_class.new(nom: 'API QF', categorie: 'api', slug: 'api-qf')).not_to be_valid
      expect(creer(nom: 'Aide publique', visible: true).update(categorie: 'api')).to be(false)
    end

    it 'laisse vide le slug d’une API ou d’un jeu de données, qui n’ont pas de page' do
      expect(described_class.create!(nom: 'API Particulier', categorie: 'api').slug).to be_nil
      expect(described_class.create!(nom: 'Base Adresse', categorie: 'base_de_donnees', visible: true).slug).to be_nil
    end
  end

  describe '#page_publique?' do
    it 'n’a une page publique que visible et avec un slug' do
      expect(described_class.new(visible: true, slug: 'acheteza')).to be_page_publique
      expect(described_class.new(visible: false, slug: 'acheteza')).not_to be_page_publique
      expect(described_class.new(visible: true, slug: nil)).not_to be_page_publique
    end
  end

  describe '#changement_de_categorie' do
    let(:dinum) { Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public') }

    def logiciel(**attributs)
      described_class.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', titre_seo: 'Acheteza en ligne',
        description_courte: 'Achats publics', permet: 'Acheter', site_internet: 'https://acheteza.fr', organisations: [dinum], **attributs)
    end

    it 'garde tout entre deux catégories qui ont une fiche' do
      solution = logiciel
      solution.update!(solution.changement_de_categorie('brique_logicielle'))

      expect(solution.reload.attributes.slice('categorie', 'slug', 'description_courte', 'permet')).to eq(
        'categorie' => 'brique_logicielle', 'slug' => 'acheteza', 'description_courte' => 'Achats publics', 'permet' => 'Acheter'
      )
    end

    it 'efface les champs de fiche en devenant un jeu de données, et garde le reste' do
      solution = logiciel
      solution.update!(solution.changement_de_categorie('base_de_donnees'))

      solution.reload
      expect([solution.slug, solution.description_courte, solution.permet, solution.site_internet]).to all(be_nil)
      expect([solution.nom, solution.titre_seo, solution.organisations]).to eq(['Acheteza', 'Acheteza en ligne', [dinum]])
    end

    it 'décoche « A une page solution » en devenant un jeu de données, pour ne pas la retrouver en revenant à API' do
      api = described_class.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true)
      api.update!(api.changement_de_categorie('base_de_donnees'))
      api.update!(api.changement_de_categorie('api'))

      expect(api.reload.attributes.slice('a_une_fiche', 'slug')).to eq('a_une_fiche' => false, 'slug' => nil)
    end

    it 'garde sa page en devenant une API, case « A une page solution » cochée' do
      solution = logiciel
      solution.update!(solution.changement_de_categorie('api'))

      expect(solution.reload.attributes.slice('categorie', 'a_une_fiche', 'slug', 'description_courte')).to eq(
        'categorie' => 'api', 'a_une_fiche' => true, 'slug' => 'acheteza', 'description_courte' => 'Achats publics'
      )
    end

    it 'efface l’identifiant data.gouv entre une API et un jeu de données, qui ne désignent pas le même objet' do
      api = described_class.create!(nom: 'API Melodi', categorie: 'api', uid_datagouv: 'melodi', datagouv_titre: 'Melodi')
      api.update!(api.changement_de_categorie('base_de_donnees'))

      expect(api.reload.attributes.slice('categorie', 'uid_datagouv', 'datagouv_titre')).to eq('categorie' => 'base_de_donnees', 'uid_datagouv' => nil, 'datagouv_titre' => nil)
    end

    it 'garde l’identifiant data.gouv d’une API qui devient une fiche' do
      api = described_class.create!(nom: 'API Melodi', categorie: 'api', uid_datagouv: 'melodi')
      expect(api.changement_de_categorie('brique_logicielle')).to eq(categorie: 'brique_logicielle')
    end

    it 'dit ce que chaque catégorie effacerait' do
      api = described_class.new(categorie: 'api')
      expect(logiciel.champs_effaces_par('api')).to be_empty
      expect(logiciel.champs_effaces_par('base_de_donnees')).to eq(described_class::CHAMPS_DE_FICHE)
      expect(logiciel.champs_effaces_par('site_de_consultation')).to be_empty
      expect(api.champs_effaces_par('base_de_donnees')).to eq([:uid_datagouv])
      expect(api.champs_effaces_par('logiciel_metier_cle_en_main')).to be_empty
    end

    it 'refuse de faire d’une solution publiée un jeu de données, qui n’a pas de page' do
      publiee = logiciel(visible: true)

      expect(publiee.categorie_possible?('base_de_donnees')).to be(false)
      expect(publiee.categorie_possible?('api')).to be(true)
      expect(publiee.categorie_possible?('brique_logicielle')).to be(true)
      publiee.categorie = 'base_de_donnees'
      publiee.slug = nil
      expect(publiee.valid?(:admin)).to be(false)
      expect(publiee.errors.of_kind?(:categorie, :page_publique)).to be(true)
    end
  end

  describe '#champ_masque?' do
    it 'masque un champ de fiche vide pour une API, tant qu’il n’est ni rempli ni en cours de saisie' do
      api = described_class.create!(nom: 'API QF', categorie: 'api')
      expect(api.champ_masque?(:site_internet)).to be(true)
      expect(described_class.new(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main').champ_masque?(:site_internet)).to be(false)
      api.site_internet = 'https://exemple.fr'
      expect(api.champ_masque?(:site_internet)).to be(false)
    end

    it 'masque l’identifiant data.gouv vide hors API et jeu de données' do
      expect(described_class.new(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main').champ_masque?(:uid_datagouv)).to be(true)
      expect(described_class.new(nom: 'API QF', categorie: 'api').champ_masque?(:uid_datagouv)).to be(false)
    end
  end

  describe '#libelle_admin' do
    it 'distingue deux homonymes par leur catégorie' do
      api = described_class.new(nom: 'API Impôt particulier', categorie: 'api')
      fiche = described_class.new(nom: 'API Impôt particulier', categorie: 'logiciel_metier_cle_en_main')
      expect([api.libelle_admin, fiche.libelle_admin]).to eq(['API Impôt particulier (API)', 'API Impôt particulier (Logiciel métier)'])
    end

    it 'garde le nom seul sans catégorie' do
      expect(described_class.new(nom: 'Acheteza').libelle_admin).to eq('Acheteza')
    end
  end

  describe '#exposees' do
    it 'returns only solutions integrated with type expose' do
      bouquet = described_class.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      france_connect = described_class.create!(nom: 'FranceConnect', categorie: 'api')
      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')
      Integration.create!(integratrice: bouquet, integree: france_connect, type_integration: 'consomme')

      expect(bouquet.exposees).to contain_exactly(api_qf)
    end
  end

  describe '#donnees_affichees' do
    let(:bouquet) { described_class.create!(nom: 'Bouquet', categorie: 'brique_logicielle') }

    def relier(type_integration, visible: true, uid_datagouv: 'uid', statut: '✅ en production')
      api = described_class.create!(nom: "API #{type_integration}", categorie: 'api', visible:, uid_datagouv:)
      Integration.create!(integratrice: bouquet, integree: api, type_integration:, statut:)
    end

    it 'répond « intégrées » quand elle intègre des données publiées, même si elle en fournit' do
      relier('expose')
      relier('consomme')
      expect(bouquet.donnees_affichees).to eq(:integrees)
    end

    it 'répond « fournies » quand elle fournit des données publiées sans en intégrer' do
      relier('expose')
      relier('consomme', statut: '⚙️ en développement')
      expect(bouquet.donnees_affichees).to eq(:fournies)
    end

    it 'ne répond rien quand ce qu’elle intègre ou fournit n’est pas affiché sur sa fiche' do
      relier('expose', visible: false)
      relier('consomme', uid_datagouv: nil)
      expect(bouquet.donnees_affichees).to be_nil
    end
  end

  describe '#demarches_simplifiables' do
    it 'liste les démarches visibles recommandant la solution, ou qu’elle intègre en production via une reco visible' do
      bouquet = described_class.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      logiciel = described_class.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main')
      portail = described_class.create!(nom: 'Portail agents', categorie: 'site_de_consultation')
      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')

      cantine = Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)
      brouillon = Demarche.create!(nom: 'Brouillon', visible: false)
      autre = Demarche.create!(nom: 'Autre', slug: 'autre', visible: true)
      Recommandation.create!(demarche: cantine, solution: bouquet, niveau: :niveau_2, visible: true)
      Recommandation.create!(demarche: brouillon, solution: bouquet, niveau: :niveau_2, visible: true)
      Recommandation.create!(demarche: autre, solution: bouquet, niveau: :niveau_2, visible: false)
      [cantine, autre].each { Recommandation.create!(demarche: it, solution: api_qf, niveau: :niveau_1) }

      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine, autre])
      Integration.create!(integratrice: portail, integree: api_qf, type_integration: 'consomme',
        demarches: [cantine])

      expect(bouquet.demarches_simplifiables).to contain_exactly(cantine)
      expect(logiciel.demarches_simplifiables).to contain_exactly(cantine)
      expect(portail.demarches_simplifiables).to be_empty
    end

    it 'suit l’ordre de saisie des recommandations, comme le site actuel' do
      bouquet = described_class.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      zoo = Demarche.create!(nom: 'Zoo', slug: 'zoo', visible: true)
      autre = Demarche.create!(nom: 'Autre', slug: 'autre-2', visible: true)
      Recommandation.create!(demarche: zoo, solution: bouquet, niveau: :niveau_2, visible: true)
      Recommandation.create!(demarche: autre, solution: bouquet, niveau: :niveau_2, visible: true)

      expect(bouquet.demarches_simplifiables).to eq([zoo, autre])
    end

    it 'compte l’intégration de la cible elle-même quand la reco vise une API en direct' do
      api = described_class.create!(nom: 'API FranceConnect', categorie: 'api')
      portail = described_class.create!(nom: 'Portail agents', categorie: 'site_de_consultation')
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine-2', visible: true)
      Recommandation.create!(demarche:, solution: api, niveau: :niveau_2, visible: true)
      Integration.create!(integratrice: portail, integree: api, type_integration: 'consomme',
        statut: '✅ en production', demarches: [demarche])

      expect(portail.demarches_simplifiables).to contain_exactly(demarche)
    end
  end

  describe '#consommees' do
    it 'liste les données intégrées en production, pas les exposées ni les intégrations en cours' do
      logiciel = described_class.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main')
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      api_statut = described_class.create!(nom: 'API Statut étudiant', categorie: 'api')
      api_fc = described_class.create!(nom: 'API FranceConnect', categorie: 'api')
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production')
      Integration.create!(integratrice: logiciel, integree: api_statut, type_integration: 'consomme',
        statut: '⚙️ en développement')
      Integration.create!(integratrice: logiciel, integree: api_fc, type_integration: 'expose')

      expect(logiciel.consommees).to contain_exactly(api_qf)
    end
  end

  describe '#integratrices_visibles' do
    it 'liste les solutions visibles intégrant en production une donnée fournie, cible comprise' do
      bouquet = described_class.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')

      logiciel = described_class.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true)
      brouillon = described_class.create!(nom: 'Portail brouillon', categorie: 'site_de_consultation')
      en_cours = described_class.create!(nom: 'Portail en cours', slug: 'portail-en-cours', categorie: 'site_de_consultation', visible: true)
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production')
      Integration.create!(integratrice: brouillon, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production')
      Integration.create!(integratrice: en_cours, integree: api_qf, type_integration: 'consomme',
        statut: '⚙️ en développement')

      expect(bouquet.integratrices_visibles).to contain_exactly(logiciel)
      expect(api_qf.integratrices_visibles).to contain_exactly(logiciel)
    end
  end

  describe '#couvertures' do
    it 'compte par intégratrice et démarche visible les données utiles intégrées (x) sur attendues (y)' do
      bouquet = described_class.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      api_statut = described_class.create!(nom: 'API Statut étudiant', categorie: 'api')
      api_extra = described_class.create!(nom: 'API Extra', categorie: 'api')
      [api_qf, api_statut, api_extra].each do |api|
        Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
      end

      cantine = Demarche.create!(nom: 'Cantine', slug: 'cantine-3', visible: true)
      autre = Demarche.create!(nom: 'Autre', slug: 'autre-3', visible: true)
      brouillon = Demarche.create!(nom: 'Brouillon', visible: false)
      Recommandation.create!(demarche: cantine, solution: api_qf, niveau: :niveau_1)
      Recommandation.create!(demarche: cantine, solution: api_statut, niveau: :niveau_1)
      Recommandation.create!(demarche: autre, solution: api_qf, niveau: :niveau_1)
      Recommandation.create!(demarche: brouillon, solution: api_qf, niveau: :niveau_1)
      Recommandation.create!(demarche: cantine, solution: api_extra, niveau: :niveau_2)
      [cantine, autre, brouillon].each { Recommandation.create!(demarche: it, solution: bouquet, niveau: :niveau_2) }

      logiciel = described_class.create!(nom: 'Acheteza', slug: 'acheteza-2', categorie: 'logiciel_metier_cle_en_main', visible: true)
      portail = described_class.create!(nom: 'Portail agents', slug: 'portail-agents', categorie: 'site_de_consultation', visible: true)
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine, autre, brouillon])
      Integration.create!(integratrice: logiciel, integree: api_statut, type_integration: 'consomme',
        statut: '⚙️ en développement', demarches: [cantine])
      Integration.create!(integratrice: portail, integree: api_extra, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])

      expect(bouquet.couvertures[logiciel.id]).to eq(cantine => [1, 2], autre => [1, 1])
      expect(bouquet.couvertures[portail.id]).to eq(cantine => [0, 2])
    end
  end

  describe 'normalisation des URLs' do
    it 'neutralise les URLs Grist qui ne sont pas http(s), le contenu étant semi-confiance' do
      solution = described_class.new(nom: 'Louche', categorie: 'brique_logicielle',
        site_internet: 'javascript:alert(1)', url_demande_acces: ' https://datapass.example/ok ')

      expect(solution.site_internet).to be_nil
      expect(solution.url_demande_acces).to eq('https://datapass.example/ok')
    end

    it 'complète en https une adresse saisie sans protocole, sans réhabiliter les autres schémas' do
      solution = described_class.new(nom: 'Pressée', site_internet: ' www.exemple.fr ',
        url_demande_acces: 'exemple.fr/demande?x=1')

      expect(solution.site_internet).to eq('https://www.exemple.fr')
      expect(solution.url_demande_acces).to eq('https://exemple.fr/demande?x=1')
      expect(described_class.new(site_internet: 'javascript:alert(1)//.fr').site_internet).to be_nil
      expect(described_class.new(site_internet: 'voir le site').site_internet).to be_nil
      expect(described_class.new(url_demande_acces: 'contact@exemple.fr').url_demande_acces).to be_nil
      expect(described_class.new(site_internet: 'http://exemple.fr').site_internet).to eq('http://exemple.fr')
    end
  end

  describe '#nb_donnees_integrees' do
    it 'compte les intégrations en production de chaque intégratrice visible, tous fournisseurs confondus' do
      bouquet = described_class.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      api_autre = described_class.create!(nom: 'API d’un autre fournisseur', categorie: 'api')
      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')
      logiciel = described_class.create!(nom: 'Acheteza', slug: 'acheteza-3', categorie: 'logiciel_metier_cle_en_main', visible: true)
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production')
      Integration.create!(integratrice: logiciel, integree: api_autre, type_integration: 'consomme',
        statut: '✅ en production')

      expect(bouquet.nb_donnees_integrees).to eq(logiciel.id => 2)
    end
  end

  describe '#integratrices_par_categorie' do
    it 'range les intégratrices des onglets publics, les plus intégrées puis par nom, sans onglet vide' do
      api_qf = described_class.create!(nom: 'API Quotient familial', categorie: 'api')
      api_autre = described_class.create!(nom: 'API d’un autre fournisseur', categorie: 'api')
      portail = described_class.create!(nom: 'Portail', slug: 'portail', categorie: 'site_de_consultation', visible: true)
      alpha = described_class.create!(nom: 'Alpha', slug: 'alpha', categorie: 'logiciel_metier_cle_en_main', visible: true)
      zeta = described_class.create!(nom: 'Zeta', slug: 'zeta', categorie: 'logiciel_metier_cle_en_main', visible: true)
      [[portail, api_qf], [alpha, api_qf], [zeta, api_qf], [zeta, api_autre]].each do |integratrice, integree|
        Integration.create!(integratrice:, integree:, type_integration: 'consomme', statut: '✅ en production')
      end

      expect(api_qf.integratrices_par_categorie).to eq('logiciel_metier_cle_en_main' => [zeta, alpha], 'site_de_consultation' => [portail])
      expect(api_qf.integratrices_par_categorie.keys).to eq(%w[logiciel_metier_cle_en_main site_de_consultation])
    end
  end

  describe '#lien_datagouv' do
    it 'pointe vers la fiche dataservice ou dataset selon la catégorie' do
      expect(described_class.new(categorie: 'api', uid_datagouv: 'abc').lien_datagouv)
        .to eq('https://www.data.gouv.fr/fr/dataservices/abc')
      expect(described_class.new(categorie: 'base_de_donnees', uid_datagouv: 'def').lien_datagouv)
        .to eq('https://www.data.gouv.fr/fr/datasets/def')
    end
  end

  describe '#fiche?' do
    it 'is false for the categories that come from APIs_et_datasets, true otherwise' do
      expect(described_class.new(categorie: 'api')).not_to be_fiche
      expect(described_class.new(categorie: 'base_de_donnees')).not_to be_fiche
      expect(described_class.new(categorie: 'brique_logicielle')).to be_fiche
      expect(described_class.new(categorie: nil)).to be_fiche
    end
  end

  describe 'absence of fiche-only fields outside fiches' do
    it 'rejects fiche content, slug or image on an api, accepts them on a fiche' do
      expect(described_class.new(nom: 'API', categorie: 'api', description_courte: 'texte')).not_to be_valid
      expect(described_class.new(nom: 'API', categorie: 'api', slug: 'api-qf')).not_to be_valid

      api = described_class.new(nom: 'API', categorie: 'api')
      api.image.attach(io: StringIO.new('img'), filename: 'i.png', content_type: 'image/png')
      expect(api).not_to be_valid

      fiche = described_class.new(nom: 'Brique', categorie: 'brique_logicielle',
        description_courte: 'texte', slug: 'brique')
      expect(fiche).to be_valid
    end
  end

  describe 'image type' do
    def avec_image(contenu, nom)
      described_class.new(nom: 'Bouquet').tap { it.image.attach(io: StringIO.new(contenu.b), filename: nom) }
    end

    it 'judges the type on the content, not the file name' do
      solution = avec_image("%PDF-1.4\n", 'capture.png')

      expect(solution).not_to be_valid
      expect(solution.errors[:image]).to eq(['doit être une image png, jpg ou webp'])
    end

    it 'accepts png, jpg and webp' do
      expect(avec_image("\x89PNG\r\n\x1A\n", 'a.png')).to be_valid
      expect(avec_image("\xFF\xD8\xFF\xE0", 'a.jpg')).to be_valid
      expect(avec_image("RIFF\x00\x00\x00\x00WEBPVP8 ", 'a.webp')).to be_valid
    end

    it 'keeps a solution valid when an image of another type was attached before' do
      solution = described_class.create!(nom: 'Bouquet')
      gif = ActiveStorage::Blob.create_and_upload!(io: StringIO.new('GIF89a'), filename: 'a.gif')
      ActiveStorage::Attachment.create!(name: 'image', record: solution, blob: gif)

      expect(solution.reload.update(nom: 'Bouquet renommé')).to be(true)
    end
  end

  describe '.visibles' do
    it 'returns only visible solutions' do
      visible = described_class.create!(nom: 'Publiée', slug: 'publiee', visible: true)
      described_class.create!(nom: 'Brouillon', visible: false)

      expect(described_class.visibles).to contain_exactly(visible)
    end
  end

  describe '#privee?' do
    it 'is public only when an operator is explicitly « Public », private otherwise, like the current site' do
      expect(described_class.create!(nom: 'Bouquet',
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])).not_to be_privee
      expect(described_class.create!(nom: 'Acheteza',
        organisations: [Organisation.create!(nom: 'Éditeur SAS', public_ou_prive: 'Privé')])).to be_privee
      expect(described_class.create!(nom: 'Babily',
        organisations: [Organisation.create!(nom: 'Babily', public_ou_prive: '')])).to be_privee
      expect(described_class.create!(nom: 'Sans opérateur')).to be_privee
    end

    it 'does not apply to APIs and datasets, which carry no badge' do
      expect(described_class.create!(nom: 'API Quotient familial', categorie: 'api')).not_to be_privee
      expect(described_class.create!(nom: 'Jeu RNA', categorie: 'base_de_donnees')).not_to be_privee
    end

    it 'applies to an API with its own page once its operators are filled in, like a brique' do
      expect(described_class.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true,
        organisations: [Organisation.create!(nom: 'Éditeur SAS', public_ou_prive: 'Privé')])).to be_privee
      expect(described_class.create!(nom: 'API Impôt particulier', categorie: 'api', a_une_fiche: true,
        organisations: [Organisation.create!(nom: 'DGFIP', public_ou_prive: 'Public')])).not_to be_privee
    end

    it 'spares an API with its own page whose operator has no type, so it stays recommendable' do
      api = described_class.create!(nom: 'API Babily', categorie: 'api', a_une_fiche: true,
        organisations: [Organisation.create!(nom: 'Babily', public_ou_prive: '')])

      expect(api).not_to be_privee
      expect(Recommandation.new(demarche: Demarche.create!(nom: 'Démarche'), solution: api, niveau: :niveau_1)).to be_valid
    end

    it 'spares an API with its own page whose operators are not filled in yet, so it stays recommendable' do
      api = described_class.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true)

      expect(api).not_to be_privee
      expect(Recommandation.new(demarche: Demarche.create!(nom: 'Démarche'), solution: api, niveau: :niveau_1)).to be_valid
    end
  end

  describe 'API recommandée qui deviendrait privée' do
    let(:editeur) { Organisation.create!(nom: 'Éditeur SAS', public_ou_prive: 'Privé') }
    let(:api) { described_class.create!(nom: 'API SFIP', categorie: 'api', organisations: [editeur]) }

    before { Recommandation.create!(demarche: Demarche.create!(nom: 'Cantine'), solution: api, niveau: :niveau_1) }

    it 'refuses to give it a page while it is recommended' do
      api.a_une_fiche = true

      expect(api).not_to be_valid(:admin)
      expect(api.errors).to be_added(:base, :api_privee_recommandee, count: 1)
    end

    it 'refuses to give its page a private operator while it is recommended' do
      api.update!(a_une_fiche: true, organisations: [])
      api.organisations = [editeur]

      expect(api).not_to be_valid(:admin)
    end
  end

  describe '.catalogue' do
    let(:entreprises) { Vocabulaire.create!(nom: 'Entreprises', slug: 'entreprises', categorie: 'usager') }
    let!(:bouquet) do
      described_class.create!(nom: 'Bouquet API Entreprise', slug: 'bouquet-api-entreprise', categorie: 'brique_logicielle', visible: true,
        description_courte: 'Les données des entreprises', vocabulaires: [entreprises],
        types_acteurs: [TypeActeur.create!(nom: 'Communes', slugs: %w[communes tout-acteurs-publics])])
    end
    let!(:eovia) { described_class.create!(nom: 'Eovia', slug: 'eovia', visible: true, description_courte: 'Logiciel de démarches') }

    before do
      described_class.create!(nom: 'API Entreprise cachée', categorie: 'api', visible: true)
      described_class.create!(nom: 'Base entreprises', categorie: 'base_de_donnees', visible: true)
      described_class.create!(nom: 'Brouillon', categorie: 'logiciel_metier_cle_en_main', visible: false)
    end

    it 'liste les fiches visibles seulement, catégorie vide comprise' do
      expect(described_class.catalogue({})).to eq([bouquet, eovia])
    end

    it 'filtre par facettes et cherche sans accents' do
      expect(described_class.catalogue('categorie-de-solution' => 'brique-technique')).to eq([bouquet])
      expect(described_class.catalogue('fournisseurs-de-service' => 'tout-acteurs-publics')).to eq([bouquet])
      expect(described_class.catalogue('target-users' => 'entreprises', 'q' => 'donnees')).to eq([bouquet])
      expect(described_class.catalogue('q' => 'demarche')).to eq([eovia])
      expect(described_class.catalogue('target-users' => 'associations,entreprises')).to eq([bouquet])
      expect(described_class.catalogue('fournisseurs-de-service' => 'etat,communes')).to eq([bouquet])
    end

    it 'filtre la catégorie de solution sur la catégorie de chaque fiche, pas sur ses mots cochés' do
      annuaire = described_class.create!(nom: 'Annuaire', slug: 'annuaire', categorie: 'site_de_consultation', visible: true)
      described_class.create!(nom: 'Cochée seulement', slug: 'cochee', visible: true, vocabulaires: [vocabulaires(:portail_de_consultation)])

      expect(described_class.catalogue('categorie-de-solution' => 'portail-consultation')).to eq([annuaire])
      expect(described_class.catalogue('categorie-de-solution' => 'brique-technique,portail-consultation')).to contain_exactly(bouquet, annuaire)
      expect(described_class.catalogue('categorie-de-solution' => 'inconnue')).to be_empty
    end
  end

  describe '.rafraichir_datagouv' do
    it 'rafraîchit chaque solution référencée sur data.gouv et renvoie les notes d’échec' do
      described_class.create!(nom: 'API QF', categorie: 'api', uid_datagouv: 'qf')
      described_class.create!(nom: 'API perdue', categorie: 'api', uid_datagouv: 'perdue')
      described_class.create!(nom: 'Brique sans fiche', categorie: 'brique_logicielle')
      stub_request(:get, 'https://www.data.gouv.fr/api/1/dataservices/qf/')
        .to_return(status: 200, body: { title: 'API Quotient familial' }.to_json)
      stub_request(:get, 'https://www.data.gouv.fr/api/1/dataservices/perdue/').to_return(status: 404)

      expect(described_class.rafraichir_datagouv).to eq(['perdue — HTTP 404'])
      expect(described_class.find_by(uid_datagouv: 'qf').datagouv_titre).to eq('API Quotient familial')
    end
  end

  describe '#rafraichir_datagouv!' do
    let(:api) { described_class.create!(nom: 'API QF (Grist)', categorie: 'api', uid_datagouv: '672cf9') }
    let(:dataservice_url) { 'https://www.data.gouv.fr/api/1/dataservices/672cf9/' }

    def stub_datagouv(url, body)
      stub_request(:get, url).to_return(status: 200, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
    end

    it 'stocke le titre, l’organisation, le logo et le type d’accès du dataservice' do
      stub_datagouv(dataservice_url, {
        title: 'API Quotient familial | Bouquet API Particulier', access_type: 'restricted',
        access_audiences: [{ role: 'private', condition: 'no' }, { role: 'local_authority_and_administration', condition: 'yes' }],
        organization: { name: 'Direction interministérielle du numérique', logo_thumbnail: 'https://avatars.test/dinum-100.png' },
        owner: nil
      })

      expect(api.rafraichir_datagouv!).to be_nil
      expect(api.reload).to have_attributes(
        datagouv_titre: 'API Quotient familial | Bouquet API Particulier',
        datagouv_organisation: 'Direction interministérielle du numérique',
        datagouv_logo: 'https://avatars.test/dinum-100.png',
        datagouv_acces: 'restricted', datagouv_acces_acteurs_publics: 'yes'
      )
    end

    it 'interroge les datasets pour une base de données et se rabat sur le producteur individuel' do
      base = described_class.create!(nom: 'Base SIRENE', categorie: 'base_de_donnees', uid_datagouv: 'sirene')
      stub_datagouv('https://www.data.gouv.fr/api/2/datasets/sirene/', {
        title: 'Base Sirene des entreprises', access_type: 'open', access_audiences: [], organization: nil,
        owner: { first_name: 'Jean', last_name: 'Dupont', avatar_thumbnail: 'https://avatars.test/jd-100.png' }
      })

      base.rafraichir_datagouv!
      expect(base.reload).to have_attributes(
        datagouv_titre: 'Base Sirene des entreprises', datagouv_organisation: 'Jean Dupont',
        datagouv_logo: 'https://avatars.test/jd-100.png', datagouv_acces: 'open', datagouv_acces_acteurs_publics: nil
      )
    end

    it 'garde les valeurs précédentes et renvoie une note quand data.gouv ne répond pas' do
      api.update!(datagouv_titre: 'Ancien titre', datagouv_acces: 'open')
      stub_request(:get, dataservice_url).to_timeout

      expect(api.rafraichir_datagouv!).to match(/672cf9 — .*Timeout/)
      expect(api.reload).to have_attributes(datagouv_titre: 'Ancien titre', datagouv_acces: 'open')
    end

    [404, 410].each do |code|
      it "efface les métadonnées d’une fiche en #{code} (retirée, ou passée d’API à jeu de données)" do
        api.update!(datagouv_titre: 'Ancien titre', datagouv_acces: 'open')
        stub_request(:get, dataservice_url).to_return(status: code)

        expect(api.rafraichir_datagouv!).to eq("672cf9 — HTTP #{code}")
        expect(api.reload).to have_attributes(datagouv_titre: nil, datagouv_acces: nil)
      end
    end

    it 'ignore les blancs autour de l’UID saisi dans Grist, sans faire d’un UID vide un nil que le scope laisserait passer' do
      expect(described_class.new(uid_datagouv: ' 672cf9 ').uid_datagouv).to eq('672cf9')
      described_class.create!(nom: 'Sans fiche', categorie: 'site_de_consultation', uid_datagouv: '')
      expect(described_class.sur_datagouv.pluck(:nom)).not_to include('Sans fiche')
    end

    it 'encode l’UID dans l’URL de la fiche' do
      api.update!(uid_datagouv: 'a/../b')
      stub_request(:get, 'https://www.data.gouv.fr/api/1/dataservices/a%2F..%2Fb/').to_return(status: 404)

      expect(api.rafraichir_datagouv!).to eq('a/../b — HTTP 404')
    end

    it 'transforme toute autre erreur en note sans interrompre la tâche' do
      stub_datagouv(dataservice_url, nil)
      expect(api.rafraichir_datagouv!).to include('672cf9 — NoMethodError')

      api.update!(uid_datagouv: 'a')
      stub_datagouv('https://www.data.gouv.fr/api/1/dataservices/a/', { title: nil, organization: 'pas un objet' })
      expect(api.rafraichir_datagouv!).to include('a — NoMethodError')
    end
  end

  describe 'changement de fiche data.gouv' do
    it 'oublie les métadonnées data.gouv quand l’UID change, jamais celles d’une autre fiche' do
      api = described_class.create!(nom: 'API', categorie: 'api', uid_datagouv: 'a', datagouv_titre: 'Titre A',
        datagouv_organisation: 'Orga A', datagouv_logo: 'a.png', datagouv_organisation_badges: %w[certified],
        datagouv_acces: 'open', datagouv_acces_acteurs_publics: 'yes')

      api.update!(nom: 'API renommée')
      expect(api.datagouv_titre).to eq('Titre A')

      api.update!(uid_datagouv: 'b')
      expect(api).to have_attributes(datagouv_titre: nil, datagouv_organisation: nil, datagouv_logo: nil,
        datagouv_organisation_badges: [], datagouv_acces: nil, datagouv_acces_acteurs_publics: nil)
    end
  end

  describe '#nouvel_identifiant_datagouv?' do
    it 'ne le dit qu’après un enregistrement qui pose ou change un identifiant non vide' do
      api = described_class.create!(nom: 'API QF', categorie: 'api', uid_datagouv: 'a')
      expect(api.nouvel_identifiant_datagouv?).to be(true)

      api.update!(nom: 'API QF renommée')
      expect(api.nouvel_identifiant_datagouv?).to be(false)

      api.update!(uid_datagouv: 'b')
      expect(api.nouvel_identifiant_datagouv?).to be(true)

      api.update!(uid_datagouv: '')
      expect(api.nouvel_identifiant_datagouv?).to be(false)
    end
  end

  describe 'identifiant data.gouv déjà utilisé, à l’enregistrement dans l’admin' do
    before { described_class.create!(nom: 'API Données du répertoire Sirene', categorie: 'api', uid_datagouv: '672cf6') }

    it 'refuse une nouvelle fiche avec l’identifiant d’une autre, en nommant celle qui l’a' do
      doublon = described_class.new(nom: 'API Sirene bis', categorie: 'api', uid_datagouv: ' 672cf6 ')
      expect(doublon.valid?(:admin)).to be(false)
      expect(doublon.errors.full_messages)
        .to eq(['Identifiant data.gouv est déjà celui de « API Données du répertoire Sirene (API) »'])
    end

    it 'accepte plusieurs fiches sans identifiant' do
      described_class.create!(nom: 'Sans fiche', categorie: 'api', uid_datagouv: '')
      expect(described_class.new(nom: 'Autre sans fiche', categorie: 'api', uid_datagouv: '').valid?(:admin)).to be(true)
      expect(described_class.new(nom: 'Sans identifiant', categorie: 'api').valid?(:admin)).to be(true)
    end

    it 'laisse modifiable un doublon déjà en base tant que son identifiant ne change pas' do
      doublon = described_class.create!(nom: 'API Sirene bis', categorie: 'api', uid_datagouv: '672cf6')

      expect(doublon.enregistrer({ nom: 'API Sirene ter' }, contexte: :admin)).to be(true)
      expect(doublon.enregistrer({ uid_datagouv: 'autre' }, contexte: :admin)).to be(true)
      expect(doublon.enregistrer({ uid_datagouv: '672cf6' }, contexte: :admin)).to be(false)
    end

    it 'refuse aussi l’identifiant d’une autre fiche dans le brouillon d’une API en ligne, sans rien enregistrer' do
      api = described_class.create!(nom: 'API Melodi', categorie: 'api', visible: true, uid_datagouv: 'melodi')

      expect(api.enregistrer({ uid_datagouv: '672cf6' }, contexte: :admin)).to be(false)
      expect(api.errors.full_messages).to eq(['Identifiant data.gouv est déjà celui de « API Données du répertoire Sirene (API) »'])
      expect(api.uid_datagouv).to eq('672cf6')
      expect(api.reload.brouillon).to be_nil
      expect(described_class.find(api.id).enregistrer({ nom: 'API Melodi Insee' }, contexte: :admin)).to be(true)
    end

    it 'laisse un enregistrement hors de l’admin, comme l’import Grist, reprendre un identifiant déjà utilisé' do
      expect(described_class.new(nom: 'API Sirene bis', categorie: 'api', uid_datagouv: '672cf6').save).to be(true)
    end
  end
end
