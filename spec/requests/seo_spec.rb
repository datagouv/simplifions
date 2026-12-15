require 'rails_helper'

RSpec.describe 'SEO' do
  SITE = '<meta name="description" content="Simplifiez les démarches et services des citoyens, entreprises et associations en récupérant pour eux leurs informations administratives grâce aux API et aux données de l&#39;État.">'.freeze

  describe 'fiches' do
    it 'titre et décrit un cas d’usage avec son nom et la première ligne de son chapo' do
      Demarche.create!(nom: 'Cantine à 1€', icone: '🥣', slug: 'cantine', visible: true,
        description_courte: "Communes, simplifiez.\nDeuxième ligne ignorée.")

      get demarche_path('cantine')

      expect(response.body).to include('<title>Démarche - Cantine à 1€ | Simplifions.data.gouv.fr</title>')
      expect(response.body).to include('<meta name="description" content="Communes, simplifiez.">')
    end

    it 'titre et décrit une solution, avec son image comme visuel de partage' do
      solution = Solution.create!(nom: 'Babily', slug: 'babily', visible: true, categorie: 'brique_logicielle',
        description_courte: 'Crèches, calculez le tarif.')
      solution.image.attach(io: StringIO.new('png'), filename: 'babily.png', content_type: 'image/png')

      get solution_path('babily')

      expect(response.body).to include('<title>Solution - Babily | Simplifions.data.gouv.fr</title>')
      expect(response.body).to include('<meta name="description" content="Crèches, calculez le tarif.">')
      expect(response.body).to match(%r{<meta property="og:image" content="http://www\.example\.com/rails/active_storage/[^"]+/babily\.png">})
    end

    it 'donne à un article son image comme visuel de partage, et rien à un article sans image' do
      get article_path('guide-base-petites-collectivites')
      expect(response.body).to match(%r{<meta property="og:image" content="http://www\.example\.com/assets/articles/image-guide-de-base-collectivites-guichet-mairie-2-\h+\.jpg">})

      get article_path('qu-est-ce-qu-une-api')
      expect(response.body).not_to include('og:image')
    end

    it 'décrit un article aux moteurs de recherche en données structurées' do
      get article_path('guide-base-petites-collectivites')

      donnees = JSON.parse(response.parsed_body.at_css('script[type="application/ld+json"]').text)
      expect(donnees).to include(
        '@context' => 'https://schema.org', '@type' => 'Article',
        'headline' => 'Mairies et petites collectivités : simplifiez vos démarches en ligne',
        'datePublished' => '2026-08-06', 'dateModified' => '2026-11-08',
        'mainEntityOfPage' => 'http://www.example.com/articles/guide-base-petites-collectivites',
        'publisher' => { '@type' => 'Organization', 'name' => 'Simplifions.data.gouv.fr', 'url' => 'http://www.example.com/' }
      )
      expect(donnees['description']).to start_with('Mairies et petites collectivités : évitez')
      expect(donnees['image']).to match(%r{\Ahttp://www\.example\.com/assets/articles/image-guide-de-base-.+\.jpg\z})
    end

    it 'ne donne aucune donnée structurée hors des articles' do
      get demarches_path

      expect(response.parsed_body.css('script[type="application/ld+json"]')).to be_empty
    end

    it 'titre une fiche par son seul title SEO, sans toucher au h1 ni à la description' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true, description_courte: 'Communes, simplifiez.',
        titre_seo: 'Tarif de cantine selon le quotient familial')
      Solution.create!(nom: 'Babily', slug: 'babily', visible: true, categorie: 'brique_logicielle', titre_seo: 'Logiciel de crèche Babily')

      get demarche_path('cantine')
      expect(response.body).to include('<title>Tarif de cantine selon le quotient familial</title>')
      expect(response.body).to include('<meta property="og:title" content="Tarif de cantine selon le quotient familial">')
      expect(response.body).to include('<meta name="description" content="Communes, simplifiez.">')
      expect(response.parsed_body.at_css('h1').text).to eq('Cantine')

      get solution_path('babily')
      expect(response.body).to include('<title>Logiciel de crèche Babily</title>')
      expect(response.parsed_body.at_css('h1').text.strip).to eq('Babily')
    end

    it 'annonce dans l’aide de l’administration le titre donné à une fiche sans title SEO' do
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)
      solution = Solution.create!(nom: 'Babily', slug: 'babily', visible: true, categorie: 'brique_logicielle')
      sign_in Admin.create!(email: 'admin@example.fr', password: 'motdepasse-solide-2026')

      [[demarche, demarche_path('cantine')], [solution, solution_path('babily')]].each do |fiche, page|
        get page
        titre = response.parsed_body.at_css('title').text.delete_suffix(' | Simplifions.data.gouv.fr')
        get "/admin/#{fiche.model_name.route_key}/#{fiche.id}/edit"
        aide = response.parsed_body.at_css("label[for=#{fiche.model_name.param_key}_titre_seo] .fr-hint-text").text
        expect(aide).to include("Vide : « #{titre.sub(fiche.nom, '<nom>')} »")
      end
    end
  end

  describe 'listes et pages statiques' do
    it 'reprend la description du site comme l’ancien, sauf les articles, et canonise les listes sans leurs filtres' do
      [demarches_path, solutions_path, about_path, terms_path, accessibility_path, sitemap_path].each do |chemin|
        get chemin
        expect(response.body).to include(SITE), chemin
      end
      get articles_path
      expect(response.body).to include('<meta name="description" content="Guides et explications')

      get demarches_path(q: 'cantine', page: 2)
      expect(response.body).to include('<link rel="canonical" href="http://www.example.com/demarches">')
    end

    it 'canonise une fiche sur son URL et porte les balises Open Graph' do
      Demarche.create!(nom: 'Cantine à 1€', slug: 'cantine', visible: true, description_courte: 'Communes, simplifiez.')

      get demarche_path('cantine')

      expect(response.body).to include('<link rel="canonical" href="http://www.example.com/demarches/cantine">')
      expect(response.body).to include('<meta property="og:title" content="Démarche - Cantine à 1€ | Simplifions.data.gouv.fr">')
      expect(response.body).to include('<meta property="og:description" content="Communes, simplifiez.">')
      expect(response.body).to include('<meta property="og:url" content="http://www.example.com/demarches/cantine">')
      expect(response.body).to include('<meta property="og:site_name" content="Simplifions.data.gouv.fr">')
      expect(response.body).to include('<meta property="og:locale" content="fr_FR">')
    end

    it 'donne à la page d’accueil le titre et la description du site' do
      get root_path

      expect(response.body).to include('<title>Simplifions.data.gouv.fr</title>')
      expect(response.body).to include(SITE)
      expect(response.body).to include('<link rel="canonical" href="http://www.example.com/">')
    end
  end

  describe 'description des fiches' do
    it 'tronque le chapo à 155 caractères sur un mot, comme l’ancien site' do
      Demarche.create!(nom: 'Longue', slug: 'longue', visible: true, description_courte: "#{'mot ' * 45}fin\nsuite")

      get demarche_path('longue')

      expect(response.body).to match(/<meta name="description" content="(mot ){37}mot…">/)
    end

    it 'garde lisibles les apostrophes d’un chapo tronqué, dans la description et l’aperçu de partage' do
      Demarche.create!(nom: 'Tarif', slug: 'tarif', visible: true, description_courte: "l'abonnement #{"d'un " * 30}fin")

      get demarche_path('tarif')

      expect(response.body).to match(/<meta name="description" content="l&#39;abonnement (d&#39;un )+d&#39;un…">/)
      expect(response.body).to match(/<meta property="og:description" content="l&#39;abonnement (d&#39;un )+d&#39;un…">/)
      expect(response.body).not_to include('&amp;#39;')
    end

    it 'retombe sur la description du site quand le chapo est vide' do
      Solution.create!(nom: 'Actradis', slug: 'actradis', visible: true, categorie: 'brique_logicielle', description_courte: '')

      get solution_path('actradis')

      expect(response.body).to include(SITE)
      expect(response.body).not_to include('content=""')
    end
  end

  describe 'servi par un autre hôte que l’adresse du site' do
    around do |exemple|
      Rails.configuration.x.adresse_du_site = 'https://simplifions.data.gouv.fr'
      host! 'production2.simplifions.example:8443'
      exemple.run
    ensure
      Rails.configuration.x.adresse_du_site = nil
    end

    it 'annonce aux moteurs de recherche l’adresse du site, pas celle de l’hôte' do
      get article_path('guide-base-petites-collectivites')

      expect(response.parsed_body.at_css('link[rel=canonical]')['href']).to eq('https://simplifions.data.gouv.fr/articles/guide-base-petites-collectivites')
      expect(response.parsed_body.at_css('meta[property="og:url"]')['content']).to eq('https://simplifions.data.gouv.fr/articles/guide-base-petites-collectivites')
      donnees = JSON.parse(response.parsed_body.at_css('script[type="application/ld+json"]').text)
      expect(donnees['mainEntityOfPage']).to eq('https://simplifions.data.gouv.fr/articles/guide-base-petites-collectivites')
      expect(donnees['publisher']['url']).to eq('https://simplifions.data.gouv.fr/')
    end

    it 'ne liste dans sitemap.xml que des URL de l’adresse du site' do
      get '/sitemap.xml'

      urls = Nokogiri::XML(response.body).remove_namespaces!.css('loc').map(&:text)
      expect(urls).to include('https://simplifions.data.gouv.fr/demarches')
      expect(urls).to all(start_with('https://simplifions.data.gouv.fr/'))
    end
  end

  describe 'GET /sitemap.xml' do
    it 'liste les pages du site et les fiches visibles du catalogue, avec leur date de modification' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true, modifie_le: Time.zone.parse('2026-08-28T10:00:00Z'))
      Demarche.create!(nom: 'Brouillon', slug: 'brouillon')
      Solution.create!(nom: 'Babily', slug: 'babily', visible: true, categorie: 'brique_logicielle')
      Solution.create!(nom: 'API Quotient familial', categorie: 'api', visible: true, uid_datagouv: 'qf')

      get '/sitemap.xml'

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/xml')
      expect(response.body).to include('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">')
      %w[/ /demarches /solutions /articles /about /doctrine-referencement-cas-usages /doctrine-referencement-solutions
         /niveaux-simplification /terms /accessibility /contact /sitemap /articles/qu-est-ce-qu-une-api
         /demarches/cantine /solutions/babily].each do |chemin|
        expect(response.body).to include("<loc>http://www.example.com#{chemin}</loc>"), chemin
      end
      expect(response.body).to include("<loc>http://www.example.com/demarches/cantine</loc>\n    <lastmod>2026-08-28</lastmod>")
      expect(response.body).to include("<loc>http://www.example.com/articles/guide-base-petites-collectivites</loc>\n    <lastmod>2026-11-08</lastmod>")
      expect(response.body).not_to include('brouillon')
      expect(response.body).not_to include('Quotient')

      get sitemap_path
      expect(response.body).to include('<h1>Plan du site</h1>')
    end

    it 'contient chaque page du plan du site' do
      get sitemap_path
      plan = response.parsed_body.css('main ul[role=list] a').pluck('href')
      get '/sitemap.xml'
      xml = Nokogiri::XML(response.body).remove_namespaces!.css('loc').map { |loc| URI(loc.text).path }

      expect(plan).not_to be_empty
      expect(xml).to include(*plan)
    end

    it 'est déclaré dans robots.txt' do
      get '/robots.txt'

      expect(response.body).to include('Sitemap: https://simplifions.data.gouv.fr/sitemap.xml')
      expect(response.body).to include('Disallow: /admin')
    end
  end
end
