require 'rails_helper'

RSpec.describe 'Solutions' do
  describe 'GET /solutions/:slug, nombre de requêtes' do
    def requetes_organisations
      requetes = 0
      compter = ->(*, details) { requetes += 1 if details[:sql].include?('organisations') && !details[:cached] && details[:name] != 'SCHEMA' }
      ActiveSupport::Notifications.subscribed(compter, 'sql.active_record') { get solution_path('bouquet') }
      requetes
    end

    def fournir_une_api(bouquet, numero)
      api = Solution.create!(nom: "API #{numero}", categorie: 'api', visible: true, uid_datagouv: "uid-#{numero}")
      Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
    end

    it 'n’augmente pas avec le nombre de données affichées' do
      bouquet = Solution.create!(nom: 'Bouquet', slug: 'bouquet', categorie: 'brique_logicielle', visible: true)
      fournir_une_api(bouquet, 1)
      avec_une_api = requetes_organisations
      (2..4).each { fournir_une_api(bouquet, it) }

      expect(requetes_organisations).to eq(avec_une_api)
    end
  end

  describe 'GET /solutions' do
    it 'liste les fiches visibles, API et jeux de données exclus' do
      Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', slug: 'acheteza', visible: true)
      Solution.create!(nom: 'Eovia sans catégorie', slug: 'eovia', visible: true)
      Solution.create!(nom: 'API Quotient familial', categorie: 'api', visible: true, uid_datagouv: 'qf')
      Solution.create!(nom: 'Brouillon', categorie: 'brique_logicielle', slug: 'brouillon')

      get solutions_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<h1 class="fr-mb-0">Solutions</h1>')
      expect(response.body).to include('<title>Solutions | Simplifions.data.gouv.fr</title>')
      expect(response.body.scan('class="fr-card fr-card--no-icon').size).to eq(2)
      expect(response.body).to include('href="/solutions/acheteza"')
      expect(response.body).to include('role="status">2 résultats')
      expect(response.body).not_to include('API Quotient familial')
      expect(response.body).not_to include('Brouillon')
      expect(response.body).not_to include('fr-pagination')
      expect(response.parsed_body.css('main a[href="/#redaction-contenu"]')).to be_empty
    end

    it 'glisse le guide des mairies après la 3e solution des communes' do
      communes = TypeActeur.create!(nom: 'Communes', slugs: %w[communes])
      4.times do |i|
        Solution.create!(nom: "Logiciel #{i}", categorie: 'logiciel_metier_cle_en_main', slug: "logiciel-#{i}",
          visible: true, types_acteurs: [communes])
      end

      get solutions_path('fournisseurs-de-service' => 'communes')

      resultats = response.parsed_body.css('#list > ul > li')
      expect(resultats.size).to eq(5)
      expect(resultats[3].at_css('a[href="/articles/guide-base-petites-collectivites"]')).to be_present

      get solutions_path
      expect(response.parsed_body.css('#list a[href="/articles/guide-base-petites-collectivites"]')).to be_empty
    end

    it 'garde le titre des filtres pour les lecteurs d’écran seulement' do
      get solutions_path

      expect(response.parsed_body.at_css('h2.fr-sr-only').text).to eq('Filtrer les solutions')
    end

    it 'remplace la liste vide par l’invitation à réinitialiser les filtres' do
      get solutions_path(q: 'zzzz')

      expect(response.body).to include("Vous n'avez pas trouvé ce que vous cherchez ?")
      expect(response.body).to include('href="/solutions"')
      expect(response.body).not_to include('role="status"')
    end

    it 'rend chaque carte comme le site : badge opérateur, chapo, usagers, acteurs et image' do
      dinum = Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')
      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', slug: 'bouquet',
        visible: true, description_courte: 'Les données des particuliers.', organisations: [dinum],
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')],
        types_acteurs: [TypeActeur.create!(nom: 'Communes')])
      bouquet.image.attach(io: StringIO.new('img'), filename: 'swagger.png', content_type: 'image/png')
      Integration.create!(integratrice: bouquet, type_integration: 'consomme', statut: '✅ en production',
        integree: Solution.create!(nom: 'API QF', categorie: 'api', visible: true, uid_datagouv: 'qf'))

      get solutions_path

      expect(response.body).to include('Solution publique | <b>DINUM</b>')
      expect(response.body).to include('Les données des particuliers.')
      expect(response.body).to include('Solution intégrant des données des <b>Particuliers</b>')
      expect(response.body).to include('Solution à destination des <b>Communes</b>')
      expect(response.body).to include('swagger.png')
    end

    it 'dit « fournissant des données » sur la tuile d’une solution qui en fournit sans en intégrer' do
      particuliers = Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')
      bouquet = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', slug: 'bouquet', visible: true,
        vocabulaires: [particuliers])
      Integration.create!(integratrice: bouquet, type_integration: 'expose',
        integree: Solution.create!(nom: 'API QF', categorie: 'api', visible: true, uid_datagouv: 'qf'))

      get solutions_path

      expect(response.body).to include('Solution fournissant des données des <b>Particuliers</b>')
    end

    it 'dit « pour les » sur la tuile d’une solution qui n’intègre ni ne fournit de données affichées' do
      Solution.create!(nom: 'NC Connect', categorie: 'brique_logicielle', slug: 'nc-connect', visible: true,
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')])

      get solutions_path

      expect(response.body).to include('Solution pour les <b>Particuliers</b>')
      expect(response.body).not_to include('Solution intégrant des données des')
    end

    it 'renvoie vers les démarches de la même recherche' do
      Solution.create!(nom: 'Démarche express', categorie: 'logiciel_metier_cle_en_main', slug: 'demarche-express', visible: true)
      2.times { |i| Demarche.create!(nom: "Démarche #{i}", slug: "demarche-#{i}", visible: true) }

      get solutions_path('q' => 'Démarche')

      page = Capybara.string(response.body)

      expect(page).to have_text('Votre recherche correspond aussi à 2 démarches référencées.')
      expect(page).to have_link('Voir les 2 démarches', href: '/demarches?q=D%C3%A9marche')
    end

    it 'propose dans « Solution recherchée » ses entrées d’aujourd’hui, sans « API » ni « Jeu de données »' do
      [solutions_path, demarches_path].each do |chemin|
        get chemin
        tags = Capybara.string(response.body).all('ul[aria-labelledby=titre-categorie-de-solution] .fr-tag', visible: :all).map { it.text.sub(/ \(\d+\)\z/, '') }
        expect(tags).to eq(['API, données, brique logicielle', 'Logiciel métier "clé en main"', 'Site de consultation'])
      end
    end

    it 'titre les filtres de public avec les mots des solutions, pas ceux des démarches' do
      get solutions_path
      titres = Capybara.string(response.body).all('p[id^=titre-]', visible: :all).map(&:text)

      expect(titres.first(2)).to eq(["Solutions avec données des\u00A0:", "Solutions à destination des\u00A0:"])
    end
  end

  describe 'GET /solutions, ordre du catalogue' do
    before do
      { 'Zoo' => nil, 'eau' => nil, 'Écoles' => nil, 'Éclairage' => 2, 'Accueil' => 2, 'Bus' => 1 }.each do |nom, ordre|
        Solution.create!(nom:, ordre:, slug: nom.parameterize, visible: true, categorie: 'logiciel_metier_cle_en_main', description_courte: 'Transport')
      end
    end

    def titres = response.parsed_body.css('.fr-card__title').map { it.text.squish }

    it 'montre d’abord les rangs croissants, puis les fiches sans rang par ordre alphabétique, accents et majuscules ignorés' do
      get solutions_path

      expect(titres).to eq(%w[Bus Accueil Éclairage eau Écoles Zoo])
    end

    it 'garde l’ordre de l’équipe avec une recherche par mot-clé' do
      get solutions_path(q: 'transport')

      expect(titres).to eq(%w[Bus Accueil Éclairage eau Écoles Zoo])
    end

    it 'trie par ordre alphabétique, rangs ignorés' do
      get solutions_path(sort: 'nom')

      expect(titres).to eq(%w[Accueil Bus eau Éclairage Écoles Zoo])
    end
  end

  describe 'contenu de la page' do
    before do
      dinum = Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')
      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', visible: true,
        slug: 'bouquet-api-particulier', description_courte: 'API distribuant les données des particuliers.',
        site_internet: 'https://particulier.api.gouv.fr/', url_demande_acces: 'https://datapass.example/bouquet',
        permet: "d'accéder aux données **certifiées**", ne_permet_pas: 'le revenu fiscal de référence',
        legende_image: 'Swagger API Particulier', organisations: [dinum],
        cree_le: Time.zone.parse('2025-09-29'), modifie_le: Time.zone.parse('2026-08-26'),
        vocabulaires: [vocabulaires(:type_api), Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')],
        types_acteurs: [TypeActeur.create!(nom: 'Communes et groupements de communes')])
      bouquet.image.attach(io: StringIO.new('png'), filename: 'swagger.png', content_type: 'image/png')

      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api', visible: true,
        uid_datagouv: '672cf982fcc8065be6e66f54')
      jeu = Solution.create!(nom: 'Jeu de données RNA', categorie: 'base_de_donnees', visible: true,
        uid_datagouv: 'abc123', datagouv_titre: 'Répertoire national des associations', datagouv_acces: 'open',
        datagouv_organisation: 'Ministère de l’Intérieur', datagouv_logo: 'https://avatars.test/minint-100.png')
      api_cachee = Solution.create!(nom: 'API cachée', categorie: 'api', uid_datagouv: 'def456')
      api_sans_uid = Solution.create!(nom: 'API sans fiche data.gouv', categorie: 'api', visible: true)
      [api_qf, jeu, api_cachee, api_sans_uid].each do |donnee|
        Integration.create!(integratrice: bouquet, integree: donnee, type_integration: 'expose')
      end
      api_fc = Solution.create!(nom: 'API FranceConnect', categorie: 'api', visible: true, uid_datagouv: 'fc789')
      Integration.create!(integratrice: bouquet, integree: api_fc, type_integration: 'consomme',
        statut: '✅ en production')

      cantine = Demarche.create!(nom: 'Tarification cantine scolaire à 1€', icone: '🥣', visible: true,
        slug: 'tarification-cantine-scolaire-a-1eur', description_courte: 'Communes, simplifiez le dispositif.')
      Recommandation.create!(demarche: cantine, solution: bouquet, niveau: :niveau_2, visible: true)
      Recommandation.create!(demarche: cantine, solution: api_qf, niveau: :niveau_1)

      editeur = Organisation.create!(nom: 'Éditeur SAS', public_ou_prive: 'Privé')
      logiciel = Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true,
        slug: 'acheteza', organisations: [editeur],
        vocabulaires: [vocabulaires(:type_profil_acheteur), vocabulaires(:type_portail_agent),
                       Vocabulaire.create!(nom: 'Dites-le-nous une fois', slug: 'dites-le-nous-une-fois', categorie: 'type_simplification')])
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])
      sans_categorie = Solution.create!(nom: 'Hub sans catégorie', visible: true, slug: 'hub-sans-categorie')
      Integration.create!(integratrice: sans_categorie, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [cantine])
      en_cours = Solution.create!(nom: 'Portail en cours', slug: 'portail-en-cours', categorie: 'site_de_consultation', visible: true)
      Integration.create!(integratrice: en_cours, integree: api_qf, type_integration: 'consomme',
        statut: '⚙️ en développement', demarches: [cantine])
      portail = Solution.create!(nom: 'Portail agents', categorie: 'site_de_consultation', visible: true,
        slug: 'portail-agents')
      Integration.create!(integratrice: portail, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production')

      get solution_path('bouquet-api-particulier')
    end

    it 'rend l’en-tête et la sidebar' do
      expect(response.body).to include('Bouquet API Particulier')
      expect(response.body).to include('Solution publique')
      expect(response.body).to include('API distribuant les données des particuliers.')
      expect(response.body).to include('Fournisseur')
      expect(response.body).to include('Particuliers')
      expect(response.body).to include('Communes et groupements de communes')
      expect(response.body).to include('Direction interministérielle du numérique')
      expect(response.body).to match(%r{le <time[^>]*>29 septembre 2025\.</time>})
      expect(response.body).to match(%r{Modifié le <time[^>]*>26 août 2026\.</time>})
      expect(response.body).to include('#possibilites-simplification')
      expect(response.body).to include('#donnees-api-utilisees')
      expect(response.body).to include('#donnees-api-fournies')
    end

    def zone_matomo(element) = element.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone']

    it 'prépare pour Matomo chaque geste de la fiche, rangé dans sa zone' do
      page = Capybara.string(response.body)

      expect(page.find('.solution-page')['data-matomo-contexte']).to eq('Bouquet API Particulier')
      site = page.find_link('Site de la solution')
      expect([zone_matomo(site), site['data-matomo-action'], site['data-matomo-nom']])
        .to eq(['Solution › En-tête', 'Ouvrir le site de la solution', 'Bouquet API Particulier [API, publique]'])
      expect(page.find_link('Demande d’accès')['data-matomo-action']).to eq('Demander un accès')
      cas_usage = page.find_link('Consulter la démarche Tarification cantine scolaire à 1€')
      expect([zone_matomo(cas_usage), cas_usage['data-matomo-action'], cas_usage['data-matomo-nom']])
        .to eq(["Solution › Cas d'usages simplifiables", "Ouvrir un cas d'usage", 'Tarification cantine scolaire à 1€'])
      expect(page.all('#solutions-integratices select').pluck('data-matomo-action'))
        .to eq(["Filtrer par cas d'usage", 'Filtrer par nombre de données intégrées', 'Trier les solutions'])
      onglet = page.first('#solutions-integratices [role="tab"]')
      expect([zone_matomo(onglet), onglet['data-matomo-action']]).to eq(['Solution › Intégratrices', 'Afficher un onglet'])
      infobulle = page.find('.cas-usage-card', text: 'Tarification', match: :first).find('button')
      expect([infobulle['data-matomo-action'], infobulle['data-matomo-nom']])
        .to eq(["Afficher l'infobulle d'intégration", 'Acheteza : Tarification cantine scolaire à 1€ [Logiciel métier, privée]'])
    end

    it 'garde un bouton « Proposer une modification » toujours visible, sans liens éparpillés' do
      bouton = response.parsed_body.at_css('a.bouton-proposer-modification')
      expect(bouton['target']).to eq('_blank')
      expect(bouton.at_css('.fr-hidden.fr-unhidden-sm').text).to eq('Proposer une modification')
      expect(bouton.at_css('.fr-hidden-sm').text).to eq('Une modification ?')
      expect(bouton.at_css('.fr-sr-only').text).to eq(' - nouvelle fenêtre')
      expect(response.parsed_body.at_css("##{bouton['aria-describedby']}[role=tooltip]").text)
        .to eq('Le contenu de Simplifions.data est collaboratif, si vous avez repéré une erreur ou un manque, écrivez-nous.')
      expect(bouton['href']).to eq('/contact/modifier-solution?solution=bouquet-api-particulier')
      expect(response.parsed_body.css('a[href="#modification-contenu"]')).to be_empty
    end

    it 'affiche les CTA vers le site et la demande d’accès, sans use_case' do
      expect(response.body).to include('href="https://particulier.api.gouv.fr/"')
      expect(response.body).to include('href="https://datapass.example/bouquet"')
      expect(response.body).to include('Site de la solution')
      expect(response.body).to include('Demande d’accès')
    end

    it 'affiche l’image d’exemple avec sa légende' do
      expect(response.body).to include('<figcaption')
      expect(response.body).to include('Swagger API Particulier')
      expect(response.body).to include('swagger.png')
    end

    it 'rend les possibilités de simplification en markdown' do
      expect(response.body).to include('<strong>certifiées</strong>')
      expect(response.body).to include('Périmètre de simplification non couvert')
      expect(response.body).to include('le revenu fiscal de référence')
    end

    it 'liste les cas d’usages simplifiables en cartes' do
      titre = response.parsed_body.at_css('.demarche-card h3')
      expect(titre.at_css('[aria-hidden=true]').text).to eq('🥣')
      expect(lu_a_voix_haute(titre)).to eq('Tarification cantine scolaire à 1€')
      expect(response.body).to include('href="/demarches/tarification-cantine-scolaire-a-1eur"')
    end

    it 'liste les données et API fournies et utilisées, visibles et référencées sur data.gouv seulement' do
      expect(response.body).to include('https://www.data.gouv.fr/fr/dataservices/672cf982fcc8065be6e66f54')
      expect(response.body).to include('https://www.data.gouv.fr/fr/datasets/abc123')
      expect(response.body).to include('https://www.data.gouv.fr/fr/dataservices/fc789')
      expect(response.body).to include('Répertoire national des associations')
      expect(response.body).to include('Jeu de données ouvert')
      expect(response.body).to include('Ministère de l’Intérieur')
      expect(response.body).to include('src="https://avatars.test/minint-100.png"')
      expect(response.body).not_to include('placehold.co')
      expect(response.body).to include('Voir le jeu de données sur Data.gouv.fr')
      expect(response.body).not_to include('API cachée')
      expect(response.body).not_to include('API sans fiche data.gouv')
      expect(response.body).not_to include('Aucun jeu de données ou API utilisé ou fourni')
    end

    it 'rend les solutions intégratrices en onglets, avec lien, badge, tags et indicateur' do
      expect(response.body).to include('id="solutions-integratices"')
      expect(response.body).to include('Solutions intégrant "Bouquet API Particulier"')
      expect(response.body).to include('Logiciels métiers (1)')
      expect(response.body).to include('Sites de consultation (1)')
      expect(response.body).to include('href="/solutions/acheteza"')
      expect(response.body).to include('Solution privée')
      expect(response.body).to include('Dites-le-nous une fois')
      expect(response.body).to match(%r{Type de solution :</p>\s*<p[^>]*>Portail agent ou Profil acheteur</p>})
      expect(response.body).to match(%r{1/1</span>\s*<button type="button" class="[^"]*integration-indicator__label" aria-describedby="(integration-indicator-\h+)"[^>]*>API ou jeux de données intégrés</button>\s*<span class="fr-tooltip fr-placement[^"]*" id="\1" role="tooltip" aria-hidden="true"><span class="[^"]*indicator--green">1</span> API et jeux de données « Bouquet API Particulier » sur les 1 utiles pour ce cas d&#39;usage ont été intégrés par cette solution\.</span>})
      cas_usage = response.parsed_body.at_css('.cas-usage-card > span')
      expect(cas_usage.at_css('[aria-hidden=true]').text).to eq('🥣')
      expect(lu_a_voix_haute(cas_usage)).to eq('Tarification cantine scolaire à 1€')
      expect(response.body).not_to include('Portail en cours')
      expect(response.body).not_to include('Hub sans catégorie')
      expect(response.body).to include('Trier par')
    end

    it 'annonce au lecteur d’écran le nombre de solutions intégratrices affichées' do
      expect(response.parsed_body.css('[role=status]').map(&:text)).to include('2 solutions disponibles')
    end

    it 'propose une modification du contenu' do
      expect(response.body).to include('Proposer une modification du contenu')
      expect(response.body).to include('de cette solution')
      expect(response.body).to include('href="/contact/modifier-solution?solution=bouquet-api-particulier"')
      expect(response.body).to include('href="/#redaction-contenu"')
      expect(response.body).not_to include('demarches-simplifiees.fr')
    end
  end

  describe 'GET /solutions/:slug' do
    it 'rend la solution visible, avec les fallbacks des contenus absents' do
      Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle',
        slug: 'bouquet-api-particulier', visible: true)

      get solution_path('bouquet-api-particulier')

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Bouquet API Particulier')
      expect(response.body).to include('Non renseigné')
      expect(response.body).to include('Aucun lien vers un site officiel actuellement.')
      expect(response.body).to include("Aucun cas d'usage n'est référencé pour cette solution actuellement.")
      expect(response.body).to include('Aucun jeu de données ou API utilisé ou fourni')
    end

    it 'renvoie depuis le sommaire vers l’avis en bas de la fiche' do
      Solution.create!(nom: 'Logiciel RH', categorie: 'logiciel_metier_cle_en_main', slug: 'logiciel-rh', visible: true)

      get solution_path('logiciel-rh')
      page = Capybara.string(response.body)
      lien = page.find('nav.fr-summary').find_link('Donner votre avis sur cette page')

      expect(page).to have_css("#{lien['href']} h2", text: 'Cette page vous a-t-elle été utile ?')
    end

    it 'demande en bas de page si la fiche a été utile, et propose d’écrire ce qui manque' do
      Solution.create!(nom: 'Logiciel RH', categorie: 'logiciel_metier_cle_en_main', slug: 'logiciel-rh', visible: true)

      get solution_path('logiciel-rh')
      avis = Capybara.string(response.body).find('[data-controller="avis-page"]')

      expect(avis).to have_css('h2', text: 'Cette page vous a-t-elle été utile ?')
      expect(avis.all('label').map { it.text.strip }).to eq(%w[Non Moyennement Oui])
      expect(avis).to have_button('Envoyer mon avis', disabled: true)
      expect(avis['data-matomo-contexte']).to eq('Solution : Logiciel RH')
      expect(avis).to have_link('Dites-nous ce qui manque', href: contact_path('donner-son-avis', solution: 'logiciel-rh'),
        visible: :all)
      expect(avis).to have_link('Écrivez-nous', href: contact_path('donner-son-avis', solution: 'logiciel-rh'), visible: :all)
    end

    it 'n’affiche pas le bloc « Données et API » vide quand des API sont utilisées mais aucune fournie' do
      logiciel = Solution.create!(nom: 'Logiciel RH', categorie: 'logiciel_metier_cle_en_main', visible: true,
        slug: 'logiciel-rh')
      api = Solution.create!(nom: 'API Quotient familial', categorie: 'api', visible: true, uid_datagouv: 'qf1')
      Integration.create!(integratrice: logiciel, integree: api, type_integration: 'consomme',
        statut: '✅ en production')

      get solution_path('logiciel-rh')

      expect(response.body).to include('Données et API utilisées')
      expect(response.body).not_to include('Aucun jeu de données ou API utilisé ou fourni')
      expect(response.body).not_to include('id="donnees-api"')
    end

    it 'n’affiche pas la section intégratrices quand aucune n’a de catégorie mappée' do
      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', visible: true,
        slug: 'bouquet-api-particulier')
      api = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
      hub = Solution.create!(nom: 'Hub sans catégorie', visible: true, slug: 'hub-sans-categorie')
      Integration.create!(integratrice: hub, integree: api, type_integration: 'consomme',
        statut: '✅ en production')

      get solution_path('bouquet-api-particulier')

      expect(response.body).not_to include('Solutions intégrant')
      expect(response.parsed_body.at_css('main').to_html).not_to include('#solutions-integratices')
    end

    it 'dit, comme les filtres, de qui elle intègre les données et à qui elle est destinée' do
      cantine = Solution.create!(nom: 'Cantine', slug: 'cantine', categorie: 'brique_logicielle', visible: true,
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')],
        types_acteurs: [TypeActeur.create!(nom: 'Tous les acteurs publics')])
      Integration.create!(integratrice: cantine, type_integration: 'consomme', statut: '✅ en production',
        integree: Solution.create!(nom: 'API QF', categorie: 'api', visible: true, uid_datagouv: 'qf'))

      get solution_path('cantine')

      expect(response.body).to include('Solution intégrant des données des <b>Particuliers</b>')
      expect(response.body).to include('Solution à destination de <b>Tous les acteurs publics</b>')
    end

    it 'dit « fournissant des données » sur la fiche d’une solution qui en fournit sans en intégrer' do
      bouquet = Solution.create!(nom: 'Bouquet', categorie: 'brique_logicielle', slug: 'bouquet', visible: true,
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')])
      Integration.create!(integratrice: bouquet, type_integration: 'expose',
        integree: Solution.create!(nom: 'API QF', categorie: 'api', visible: true, uid_datagouv: 'qf'))

      get solution_path('bouquet')

      expect(response.body).to include('Solution fournissant des données des <b>Particuliers</b>')
    end

    it 'dit « pour les » sur la fiche d’une solution qui n’intègre ni ne fournit de données affichées' do
      Solution.create!(nom: 'NC Connect', categorie: 'brique_logicielle', slug: 'nc-connect', visible: true,
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')])

      get solution_path('nc-connect')

      expect(response.body).to include('Solution pour les <b>Particuliers</b>')
      expect(response.body).not_to include('Solution intégrant des données des')
    end

    it 'renvoie 404 pour une solution non visible' do
      Solution.create!(nom: 'Brouillon', categorie: 'brique_logicielle', slug: 'brouillon', visible: false)

      get solution_path('brouillon')

      expect(response).to have_http_status(:not_found)
    end

    it 'renvoie 404 pour un slug inconnu' do
      get solution_path('nexiste-pas')

      expect(response).to have_http_status(:not_found)
    end

    it 'renvoie 404 pour une API, qui n’a pas de page' do
      Solution.create!(nom: 'API Quotient familial', categorie: 'api', visible: true)

      get solution_path('api-quotient-familial')

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /solutions/:slug, API avec fiche' do
    before do
      sfip = Solution.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true, slug: 'api-sfip', visible: true,
        description_courte: 'Fiabiliser les tiers.', uid_datagouv: 'sfip-uid', datagouv_titre: 'API Service Finances Publiques',
        organisations: [Organisation.create!(nom: 'DGFiP', public_ou_prive: 'Public')])
      facturation = Demarche.create!(nom: 'Facturation des particuliers', visible: true, slug: 'facturation')
      Recommandation.create!(demarche: facturation, solution: sfip, niveau: :niveau_2, visible: true)
      astre = Solution.create!(nom: 'Astre GF', categorie: 'logiciel_metier_cle_en_main', slug: 'astre-gf', visible: true)
      Integration.create!(integratrice: astre, integree: sfip, type_integration: 'consomme',
        statut: '✅ en production', demarches: [facturation])
    end

    it 'a sa page, avec sa carte data.gouv dans les données fournies et ses solutions intégratrices comptées pour la démarche' do
      get solution_path('api-sfip')

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Données et API fournies')
      expect(response.body).to include('https://www.data.gouv.fr/fr/dataservices/sfip-uid')
      expect(response.body).to include('href="/solutions/astre-gf"')
      expect(response.body).to include('href="/demarches/facturation"')
      expect(response.parsed_body.at_css('.integration-indicator').text.squish).to start_with('1/1 API ou jeux de données intégrés')
    end

    it 'figure dans le catalogue, avec les briques techniques, et dans les deux plans du site' do
      get solutions_path('categorie-de-solution' => 'brique-technique')
      expect(response.body).to include('href="/solutions/api-sfip"')

      get '/sitemap.xml'
      expect(response.body).to include('<loc>http://www.example.com/solutions/api-sfip</loc>')
      get sitemap_path
      expect(response.body).to include('href="/solutions/api-sfip"')
    end
  end

  describe 'cartes des cas d’usages simplifiables' do
    let(:bouquet) do
      Solution.create!(nom: 'Bouquet API Entreprise', slug: 'bouquet-api-entreprise', categorie: 'brique_logicielle', visible: true,
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
    end
    let(:bodacc) { Solution.create!(nom: 'API BODACC', categorie: 'api') }
    let(:acheteza) { Solution.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true) }
    let(:page) { Capybara.string(response.body) }

    def demarche_recommandant_le_bouquet(nom)
      demarche = Demarche.create!(nom:, visible: true, description_courte: "Description de #{nom}.")
      Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true)
      Recommandation.create!(demarche:, solution: bodacc, niveau: :niveau_1, visible: true)
      demarche
    end

    def zone_matomo(element) = element.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone']
    def cartes = page.find(%([data-matomo-zone="Solution › Cas d'usages simplifiables"]))
    def carte(nom) = cartes.find('.demarche-card', text: nom)

    def liens_matomo(nom) = carte(nom).all('a').map { [zone_matomo(it), it['data-matomo-action'], it['data-matomo-nom']] }

    before do
      Integration.create!(integratrice: bouquet, integree: bodacc, type_integration: 'expose')
      marches = demarche_recommandant_le_bouquet('Marchés publics')
      Integration.create!(integratrice: acheteza, integree: bodacc, type_integration: 'consomme', statut: '✅ en production', demarches: [marches])
      demarche_recommandant_le_bouquet('Cantine')
    end

    it 'mène à la démarche par « Consulter la démarche », sans description, la carte et son titre n’étant plus des liens' do
      get solution_path('bouquet-api-entreprise')

      expect(carte('Cantine')).to have_no_text('Description de Cantine.')
      expect(carte('Cantine').all('a').map { [it.text.squish, it[:href]] }).to eq([['Consulter la démarche Cantine', '/demarches/cantine']])
      expect(cartes).to have_no_css('.fr-enlarge-link')
    end

    it 'mène la source de données recommandée aux solutions qui intègrent ses données, sauf quand aucune ne l’a fait' do
      get solution_path('bouquet-api-entreprise')

      voir = carte('Marchés publics').find_link('Solutions intégrant "Bouquet API Entreprise" pour cette démarche')
      expect(voir[:href]).to eq('/demarches/marches-publics#solutions-integratrices')
      expect(carte('Marchés publics')).to have_no_link('Comparer avec les autres solutions')
      expect(carte('Cantine').all('a').size).to eq(1)
      expect(liens_matomo('Marchés publics').first)
        .to eq(["Solution › Cas d'usages simplifiables", 'Solutions intégrant la source pour cette démarche', 'Marchés publics'])
    end

    it 'propose à la solution qui intègre les données de se comparer avec les autres solutions' do
      get solution_path('acheteza')

      comparer = carte('Marchés publics').find_link('Comparer avec les autres solutions')
      expect(comparer[:href]).to eq('/demarches/marches-publics#solutions-integratrices')
      expect(liens_matomo('Marchés publics'))
        .to eq([["Solution › Cas d'usages simplifiables", 'Comparer avec les autres solutions', 'Marchés publics'],
                ["Solution › Cas d'usages simplifiables", "Ouvrir un cas d'usage", 'Marchés publics']])
    end

    it 'montre sur la carte combien des API utiles au cas d’usage la solution intègre' do
      get solution_path('acheteza')

      expect(carte('Marchés publics').text(:all).squish).to include('1/1 API ou jeux de données intégrés')
      infobulle = carte('Marchés publics').find('button.integration-indicator__label')
      expect([zone_matomo(infobulle), infobulle['data-matomo-action'], infobulle['data-matomo-nom']])
        .to eq(["Solution › Cas d'usages simplifiables", "Afficher l'infobulle d'intégration", 'Acheteza : Marchés publics [Logiciel métier]'])
    end

    it 'ne montre pas de compteur sur la fiche d’une source de données recommandée' do
      get solution_path('bouquet-api-entreprise')

      expect(cartes).to have_no_css('.integration-indicator')
    end
  end

  describe 'ordre des données et API fournies' do
    it 'range par ordre choisi, puis celles sans ordre, chaque fois par nom' do
      bouquet = Solution.create!(nom: 'Bouquet', slug: 'bouquet', categorie: 'brique_logicielle', visible: true)
      [['API Beta', nil], ['API Zeta', 2], ['API Yota', 1], ['API Alpha', nil], ['API Xi', 1]].each do |nom, ordre|
        api = Solution.create!(nom:, categorie: 'api', visible: true, uid_datagouv: nom.parameterize)
        Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose', ordre:)
      end

      get solution_path('bouquet')

      titres = response.parsed_body.css('section:has(#donnees-api-fournies) .dataservice-card .fr-text--md a').map { it.text.squish }
      expect(titres).to eq(['API Xi', 'API Yota', 'API Zeta', 'API Alpha', 'API Beta'])
    end

    it 'range celles sans ordre par le titre affiché sur la carte' do
      bouquet = Solution.create!(nom: 'Bouquet', slug: 'bouquet', categorie: 'brique_logicielle', visible: true)
      [['API Alpha', 'Zoologie'], ['API Bravo', nil]].each do |nom, datagouv_titre|
        api = Solution.create!(nom:, datagouv_titre:, categorie: 'api', visible: true, uid_datagouv: nom.parameterize)
        Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
      end

      get solution_path('bouquet')

      titres = response.parsed_body.css('section:has(#donnees-api-fournies) .dataservice-card .fr-text--md a').map { it.text.squish }
      expect(titres).to eq(['API Bravo', 'Zoologie'])
    end
  end

  describe 'onglets des solutions intégratrices' do
    it 'nomme l’onglet des briques logicielles' do
      bouquet = Solution.create!(nom: 'Bouquet', slug: 'bouquet', categorie: 'brique_logicielle', visible: true)
      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')
      brique = Solution.create!(nom: 'Connecteur', slug: 'connecteur', categorie: 'brique_logicielle', visible: true)
      Integration.create!(integratrice: brique, integree: api_qf, type_integration: 'consomme', statut: '✅ en production')

      get solution_path('bouquet')

      expect(response.parsed_body.css('.fr-tabs__tab').map { it.text.squish }).to eq(['API, jeu de données ou brique logicielle (1)'])
    end
  end

  describe 'GET /solutions/:slug, données obtenues par une brique' do
    def api(nom) = Solution.create!(nom:, categorie: 'api', visible: true, uid_datagouv: nom.parameterize)
    def integre(integratrice, integree) = Integration.create!(integratrice:, integree:, type_integration: 'consomme', statut: '✅ en production')

    it 'montre ce que le logiciel obtient par Pass marché dans une tuile de la brique, liste repliée, y compris ce qu’il intègre aussi en direct' do
      logiciel = Solution.create!(nom: 'Profil acheteur', categorie: 'logiciel_metier_cle_en_main', slug: 'profil-acheteur', visible: true)
      pass_marche = Solution.create!(nom: 'Pass marché', categorie: 'brique_logicielle', slug: 'pass-marche', visible: true,
        vocabulaires: [vocabulaires(:type_api), Vocabulaire.create!(nom: "Hub d'échange", slug: 'hub-d-echange', categorie: 'type_solution')],
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      sirene = api('API Sirene')
      [sirene, api('Attestation fiscale')].each { integre(pass_marche, it) }
      integre(logiciel, sirene)
      integre(logiciel, pass_marche)

      get solution_path('profil-acheteur')

      section = response.parsed_body.at_css('#donnees-api-utilisees').parent
      tuile = section.at_css('.solution-integratrice-card')
      expect(section.css('h3').map { it.text.squish }).to eq(['API Sirene', 'Via la brique logicielle « Pass marché »'])
      expect(tuile.at_css('h3 a')['href']).to eq('/solutions/pass-marche')
      expect(tuile.text.squish).to include('Solution publique | DINUM').and include("API · Hub d'échange")
      bouton = tuile.at_css('button.fr-accordion__btn')
      expect([bouton.text.squish, bouton['aria-expanded']]).to eq(['2 API utilisables par « Profil acheteur » via « Pass marché »', 'false'])
      expect(tuile.at_css("##{bouton['aria-controls']}.fr-collapse").css('h5').map { it.text.squish }).to eq(['API Sirene', 'Attestation fiscale'])
      expect(tuile.at_css('a.fr-link').text.squish).to eq('Voir la fiche Pass marché')
      expect(tuile.at_css('a.fr-link')['href']).to eq('/solutions/pass-marche')
    end
  end
end
