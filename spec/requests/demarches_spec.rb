require 'rails_helper'

RSpec.describe 'Demarches' do
  describe 'GET /demarches' do
    before do
      21.times { |i| Demarche.create!(nom: "Démarche #{i}", slug: "demarche-#{i}", visible: true) }
      Demarche.create!(nom: 'Brouillon invisible', slug: 'brouillon')
    end

    it 'liste les démarches visibles par pages de 20, avec compteur et pagination' do
      get demarches_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<h1 class="fr-mb-0">Cas d&#39;usages</h1>')
      expect(response.body.scan('class="demarche-card').size).to eq(20)
      expect(response.body).to include('href="/demarches/demarche-0"')
      expect(response.body).to include('role="status">21 résultats')
      expect(response.body).to include('<section id="list"')
      expect(response.body).to include('fr-pagination')
      expect(response.body).to include('href="/demarches?page=2"')
      expect(response.body).not_to include('Brouillon invisible')
    end

    it 'garde le titre des filtres pour les lecteurs d’écran seulement' do
      get demarches_path

      expect(response.parsed_body.at_css('h2.fr-sr-only').text).to eq("Filtrer les cas d'usages")
    end

    it 'range pour Matomo chaque geste du catalogue dans sa zone' do
      Demarche.find_by!(slug: 'demarche-0').update!(types_acteurs: [TypeActeur.create!(nom: 'Départements', slugs: %w[departements])])
      get demarches_path
      page = Capybara.string(response.body)
      zone = ->(element) { element.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone'] }
      mesure = ->(element) { [zone.call(element), element['data-matomo-action'], element['data-matomo-nom']] }

      expect(mesure.call(page.find_button('Départements (1)')))
        .to eq(["Catalogue cas d'usages › Filtres", 'Choisir un filtre', 'Démarches gérées par : Départements'])
      expect(mesure.call(page.find('select#sort'))).to eq(["Catalogue cas d'usages › Résultats", 'Trier les résultats', nil])
      carte = page.first('.demarche-card a')
      expect(mesure.call(carte)).to eq(["Catalogue cas d'usages › Résultats", "Ouvrir un cas d'usage", carte.text])
      expect(mesure.call(page.find_link('2'))).to eq(["Catalogue cas d'usages › Résultats", 'Changer de page', '2'])
      expect(page.find_link('Page suivante')['data-matomo-nom']).to eq('Page suivante')
      expect(mesure.call(page.find_link('proposer une nouvelle démarche')))
        .to eq(["Catalogue cas d'usages › Proposer", 'Proposer une nouvelle démarche', nil])
      expect(page.find_link('Doctrine de référencement des démarches')['data-matomo-action']).to eq('Lire la doctrine')
    end

    it 'mesure la réinitialisation des filtres quand rien ne correspond' do
      get demarches_path(q: 'zzzz')

      expect(Capybara.string(response.body).find_link('Réinitialiser les filtres')['data-matomo-action'])
        .to eq('Réinitialiser les filtres')
    end

    it 'propose une nouvelle démarche, avec la doctrine de référencement' do
      get demarches_path

      titre = response.parsed_body.at_css('#titre-proposer-demarche')
      expect(titre.at_css('[aria-hidden=true]').text).to eq('✒️')
      expect(lu_a_voix_haute(titre)).to eq('Proposer une nouvelle démarche')
      expect(response.parsed_body.text).to include('Doctrine de référencement des démarches')
      expect(response.body).to include('href="/contact/nouveau-cas-usage"')
      expect(response.parsed_body.css('main a[href="/#redaction-contenu"]')).to be_empty
      expect(response.body).to include('href="/doctrine-referencement-cas-usages"')
      expect(response.parsed_body.css('a.bouton-proposer-modification')).to be_empty
    end

    it 'rend chaque carte comme le site : titre, chapo, usagers et acteurs triés' do
      Demarche.create!(nom: 'Cantine à 1€', icone: '🥣', slug: 'cantine', visible: true,
        description_courte: "Communes, simplifiez.\nDeuxième ligne ignorée.",
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')],
        types_acteurs: [TypeActeur.create!(nom: 'Départements'), TypeActeur.create!(nom: 'Communes')])

      get demarches_path(q: 'cantine')

      lien = response.parsed_body.at_css('.demarche-card h3 a')
      expect(lien.at_css('[aria-hidden=true]').text).to eq('🥣')
      expect(lu_a_voix_haute(lien)).to eq('Cantine à 1€')
      expect(response.body).to include('Communes, simplifiez.')
      expect(response.body).not_to include('Deuxième ligne')
      expect(response.body).to include('Démarche à destination des <b>Particuliers</b>')
      expect(response.body).to include('fr-text--right')
      expect(response.body).to include('Gérée par les <b>Communes</b> et <b>Départements</b>')
    end

    it 'propose les usagers en tags sélectionnables comptés, à cumuler, qui ramènent sur les résultats' do
      particuliers = Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')
      entreprises = Vocabulaire.create!(nom: 'Entreprises', slug: 'entreprises', categorie: 'usager')
      Demarche.find_by!(slug: 'demarche-0').update!(vocabulaires: [particuliers])
      Demarche.find_by!(slug: 'demarche-1').update!(vocabulaires: [entreprises])

      get demarches_path('target-users' => 'particuliers', 'q' => 'Démarche')
      page = Capybara.string(response.body)

      groupe = page.find('ul.fr-tags-group', text: 'Entreprises')
      expect(page.find("##{groupe['aria-labelledby']}").text).to eq("Démarches à destination des\u00A0:")
      choisi = groupe.find_button('Particuliers (1)')
      expect([choisi['aria-pressed'], choisi[:name], choisi[:value]]).to eq(['true', 'target-users', ''])
      ajout = groupe.find_button('Entreprises (1)')
      expect([ajout['aria-pressed'], ajout[:value]]).to eq(%w[false particuliers,entreprises])
      expect(page.find('form.catalogue input[type=hidden][name="target-users"]', visible: :all).value).to eq('particuliers')
      expect(page).to have_no_button('Appliquer les filtres')
      expect(page.find('form.catalogue')[:action]).to eq('/demarches#resultats')
      expect(page.find('#resultats[tabindex="-1"][role=status]').text).to eq('1 résultat sur 21')
    end

    it 'applique le tag cliqué, envoyé après la sélection en cours, et garde les démarches de l’un ou l’autre' do
      particuliers = Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')
      entreprises = Vocabulaire.create!(nom: 'Entreprises', slug: 'entreprises', categorie: 'usager')
      Demarche.find_by!(slug: 'demarche-0').update!(vocabulaires: [particuliers])
      Demarche.find_by!(slug: 'demarche-1').update!(vocabulaires: [entreprises])

      get '/demarches?target-users=particuliers&target-users=particuliers%2Centreprises'

      expect(Capybara.string(response.body).find('#resultats').text).to eq('2 résultats sur 21')
    end

    it 'montre d’abord communes, départements, régions et État, puis les autres acteurs à déplier' do
      publics = TypeActeur.create!(nom: 'Préfectures', slugs: %w[etat tout-acteurs-publics])
      Demarche.find_by!(slug: 'demarche-0').update!(types_acteurs: [publics])

      get demarches_path('fournisseurs-de-service' => 'tout-acteurs-publics', 'q' => 'Démarche')
      page = Capybara.string(response.body)

      groupes = page.all('ul[aria-labelledby="titre-fournisseurs-de-service"]')
      expect(groupes.first.all('button.fr-tag').map { it.text.sub(/ \(\d+\)\z/, '') })
        .to eq(['Communes et groupements', 'Départements', 'Régions', 'État'])
      autres = page.find('details[open]', text: 'Afficher les 5 autres')
      expect(autres.find('summary').text).to eq('Afficher les 5 autres')
      expect(autres.find('button[aria-pressed=true]').text).to eq('Tous les acteurs publics (1)')
      expect(groupes.first.find_button('État (1)')[:value]).to eq('etat,tout-acteurs-publics')
      expect(page).to have_no_select('Démarches gérées par')
      expect(page).to have_no_button('Ajouter')
      expect(page.find('#resultats').text).to eq('1 résultat sur 21')
      expect(page.find('form.catalogue').find_button('Trier')[:type]).to eq('submit')
    end

    it 'range le type de simplification dans « Plus de filtres », ouvert seulement quand il est choisi' do
      Vocabulaire.create!(nom: 'DLNUF', slug: 'dlnuf', categorie: 'type_simplification')
      Vocabulaire.create!(nom: 'Brique', slug: 'brique-technique', categorie: 'solution')

      get demarches_path
      page = Capybara.string(response.body)
      plus = page.find('details', text: 'Plus de filtres')
      expect([plus.find('summary').text, plus[:open]]).to eq(['Plus de filtres', nil])
      expect(plus).to have_button('Dites-le nous une fois (0)', visible: :hidden, disabled: true)
      expect(page.all('p[id^=titre-]', visible: :all).map(&:text))
        .to eq(["Démarches à destination des\u00A0:", "Démarches gérées par\u00A0:", "Solution recherchée\u00A0:", "Type de simplification des démarches\u00A0:"])

      get demarches_path('types-de-simplification' => 'dlnuf')
      expect(Capybara.string(response.body).find('details[open]', text: 'Plus de filtres')).to have_css('button[aria-pressed=true]')
    end

    it 'garde le bouton Trier pour valider le tri, décrit au lecteur d’écran, que le script cache tant que le tri ne change pas' do
      get demarches_path
      page = Capybara.string(response.body)

      tri = page.find_field('Trier par :')
      expect(tri['data-action']).to eq('change->filtres-catalogue#comparerTri')
      expect(page.find("##{tri['aria-describedby']}").text).to eq('Le tri s’applique avec le bouton Trier qui suit.')
      expect(page.find('[data-filtres-catalogue-target=boutonTri]')).to have_button('Trier')
    end

    it 'grise les tags qui ne mènent à aucun résultat, sauf un tag choisi pour pouvoir le retirer' do
      Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')

      get demarches_path('target-users' => 'particuliers')
      page = Capybara.string(response.body)

      expect(page.find_button('Particuliers (0)')[:value]).to eq('')
      expect(page.find_button('Communes et groupements (0)', disabled: true)[:type]).to eq('button')
      expect(page.find('#resultats[tabindex="-1"]').text).to eq("Vous n'avez pas trouvé ce que vous cherchez ?")
    end

    it 'garde fermés les autres acteurs quand aucun d’eux n’est choisi' do
      get demarches_path('fournisseurs-de-service' => 'communes')

      expect(Capybara.string(response.body).find('details', text: 'Afficher les 5 autres')[:open]).to be_nil
    end

    it 'propose les facettes préremplies' do
      communes = TypeActeur.create!(nom: 'Communes', slugs: %w[communes tout-acteurs-publics])
      Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')
      Vocabulaire.create!(nom: '💠💠 DLNUF', slug: 'dlnuf', categorie: 'type_simplification')
      Vocabulaire.create!(nom: 'Brique technique', slug: 'brique-technique', categorie: 'solution')
      Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', slug: 'acheteza', visible: true,
        description_courte: 'Démarches des communes', types_acteurs: [communes])
      Demarche.find_by!(slug: 'demarche-0').update!(types_acteurs: [communes])

      get demarches_path('fournisseurs-de-service' => 'communes', 'sort' => '-created', 'q' => 'Démarche')

      page = Capybara.string(response.body)
      expect(page.find('button[aria-pressed=true]', text: 'Communes et groupements')[:value]).to eq('')
      expect(page).to have_button('Particuliers (0)', disabled: true)
      expect(page).to have_button('Dites-le nous une fois (0)', visible: :all, disabled: true)
      expect(page).to have_button('API, données, brique logicielle (0)', disabled: true)
      expect(response.body).to include('<option selected="selected" value="-created">Date de création</option>')
      expect(response.body).not_to include('form#submit')
    end

    it 'ne propose plus de changer de catalogue parmi les filtres' do
      get demarches_path
      page = Capybara.string(response.body)

      expect(page).to have_css('form.catalogue')
      expect(page.find('form.catalogue')).to have_no_link(href: %r{\A/solutions})
    end

    it 'glisse après la 3e carte l’invitation à voir les solutions de la même recherche, en gardant filtres et tri' do
      Solution.create!(nom: 'Démarche express', categorie: 'logiciel_metier_cle_en_main', slug: 'demarche-express', visible: true)

      get demarches_path('q' => 'Démarche', 'sort' => '-created')
      page = Capybara.string(response.body)
      bouton = page.find_link('Voir la solution')
      cartes = response.body.enum_for(:scan, 'class="demarche-card').map { Regexp.last_match.begin(0) }

      expect(page).to have_text('Votre recherche correspond aussi à 1 solution référencée.')
      expect(bouton[:href]).to eq('/solutions?q=D%C3%A9marche&sort=-created')
      expect([bouton['data-matomo-action'], bouton.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone']])
        .to eq(['Changer de catalogue', "Catalogue cas d'usages › Résultats"])
      expect(response.body.index('Voir la solution')).to be_between(cartes[2], cartes[3])
      expect(response.body).not_to include("Vous n'avez pas trouvé")
      expect(page).to have_no_link('Réinitialiser les filtres')
    end

    it 'ne glisse l’invitation à voir les solutions qu’en première page' do
      Solution.create!(nom: 'Démarche express', categorie: 'logiciel_metier_cle_en_main', slug: 'demarche-express', visible: true)

      get demarches_path('q' => 'Démarche', 'page' => 2)

      expect(response.body).not_to include('Votre recherche correspond aussi')
    end

    it 'invite à voir les solutions dans l’encart qui remplace une liste vide' do
      2.times { |i| Solution.create!(nom: "Logiciel rare #{i}", categorie: 'logiciel_metier_cle_en_main', slug: "rare-#{i}", visible: true) }

      get demarches_path('q' => 'Logiciel rare')
      page = Capybara.string(response.body)

      expect(page).to have_text('Votre recherche correspond aussi à 2 solutions référencées.')
      expect(page).to have_link('Voir les 2 solutions', href: '/solutions?q=Logiciel+rare')
      expect(page).to have_link('Réinitialiser les filtres', href: '/demarches')
    end

    it 'ne glisse pas d’invitation à voir les solutions sans recherche, ni quand aucune ne correspond' do
      Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', slug: 'acheteza', visible: true)

      get demarches_path
      expect(response.body).not_to include('Votre recherche correspond aussi')

      get demarches_path('q' => 'Démarche')
      expect(response.body).not_to include('Votre recherche correspond aussi')
    end

    it 'glisse le guide des mairies après la 3e démarche des communes, en première page seulement' do
      communes = TypeActeur.create!(nom: 'Communes', slugs: %w[communes])
      Demarche.find_each { |demarche| demarche.update!(types_acteurs: [communes]) }
      guide = '/articles/guide-base-petites-collectivites'

      get demarches_path('fournisseurs-de-service' => 'communes')
      resultats = response.parsed_body.css('#list > ul > li')
      expect(resultats[3].text).to include('Vous êtes une mairie ou une petite collectivité ? Nous vous recommandons cet article :')
      carte = resultats[3].at_css('.fr-card--horizontal')
      expect(carte.at_css("h3 a[href='#{guide}']").text).to eq('Mairies et petites collectivités : simplifiez vos démarches en ligne')
      expect(carte.text).to include('Guide de base')
      expect(resultats.css("a[href='#{guide}']").size).to eq(1)
      expect(resultats.css('.demarche-card').size).to eq(20)

      get demarches_path('fournisseurs-de-service' => 'communes', page: 2)
      expect(response.parsed_body.css("#list a[href='#{guide}']")).to be_empty
    end

    it 'ne glisse le guide des mairies ni sans filtre, ni pour les autres collectivités' do
      get demarches_path
      expect(response.parsed_body.css('#list a[href="/articles/guide-base-petites-collectivites"]')).to be_empty

      get demarches_path('fournisseurs-de-service' => 'tout-collectivites-territoires')
      expect(response.parsed_body.css('#list a[href="/articles/guide-base-petites-collectivites"]')).to be_empty
    end

    it 'garde le guide des mairies quand les communes sont choisies avec d’autres acteurs' do
      communes = TypeActeur.create!(nom: 'Communes', slugs: %w[communes])
      Demarche.find_by!(slug: 'demarche-0').update!(types_acteurs: [communes])

      get demarches_path('fournisseurs-de-service' => 'departements,communes')

      expect(response.parsed_body.css('#list a[href="/articles/guide-base-petites-collectivites"]').size).to eq(1)
    end

    it 'glisse le guide des mairies après la dernière démarche quand il y en a moins de 3' do
      communes = TypeActeur.create!(nom: 'Communes', slugs: %w[communes])
      Demarche.find_by!(slug: 'demarche-0').update!(types_acteurs: [communes])

      get demarches_path('fournisseurs-de-service' => 'communes')

      resultats = response.parsed_body.css('#list > ul > li')
      expect(resultats.size).to eq(2)
      expect(resultats.last.at_css('a[href="/articles/guide-base-petites-collectivites"]')).to be_present
    end

    it 'ramène une page hors plage à la dernière, sans pagination quand tout tient sur une page' do
      get demarches_path(page: 2, q: 'Démarche 20')

      expect(response.body.scan('class="demarche-card').size).to eq(1)
      expect(response.body).to include('role="status">1 résultat sur 21<')
      expect(response.body).not_to include('fr-pagination')
    end

    it 'garde les liens de pagination sur /demarches quels que soient les paramètres reçus' do
      get '/demarches?host=evil.com&protocol=ftp&controller=articles&action=show&script_name=/x&page=1'

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('href="/demarches?page=2"')
      expect(response.body).not_to include('evil.com')
      expect(response.body).to match(/fr-pagination__link--first[^>]*aria-disabled="true"/)
      expect(response.body).not_to match(/fr-pagination__link--first[^>]*aria-current/)
      expect(response.body).to match(/aria-current="page"[^>]*title="Page 1"|title="Page 1"[^>]*aria-current="page"/)
    end

    it 'ne reprend dans les liens de pagination que les filtres du catalogue' do
      get '/demarches?q=demarche&params[q]=autre&foo=bar'

      expect(response.parsed_body.at_css('.fr-pagination a[title="Page 2"]')['href']).to eq('/demarches?page=2&q=demarche')
    end

    it 'remplace la liste vide par l’invitation à réinitialiser les filtres, comme le site' do
      get demarches_path(q: 'zzzz', 'target-users' => 'particuliers')

      expect(Capybara.string(response.body).find('#resultats[tabindex="-1"][data-filtres-catalogue-target=compteur]').text)
        .to eq("Vous n'avez pas trouvé ce que vous cherchez ?")
      expect(response.body).to include('Essayez de réinitialiser les filtres pour élargir votre recherche.')
      expect(response.body).to include('href="/demarches"')
      expect(response.body).to include('Réinitialiser les filtres')
      expect(response.body).to include('magnifying_glass')
      expect(response.body).not_to include('role="status"')
      expect(response.body).not_to include('Trier par')
      expect(response.body).not_to include('class="demarche-card')
    end

    it 'accepte la valeur en forme tag publiée par le site actuel' do
      communes = TypeActeur.create!(nom: 'Communes', slugs: %w[communes])
      Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')
      Demarche.find_by!(slug: 'demarche-0').update!(types_acteurs: [communes],
        vocabulaires: [Vocabulaire.find_by!(slug: 'particuliers')])

      get demarches_path('target-users' => 'simplifions-v2-target-users-particuliers',
        'fournisseurs-de-service' => 'simplifions-v2-fournisseurs-de-service-communes')

      expect(response.body).to include('role="status">1 résultat sur 21<')
      expect(response.body).to include('href="/demarches/demarche-0"')
    end

    it 'ignore les paramètres non scalaires ou hors plage' do
      get '/demarches?page[]=1&target-users[a]=b&q[]=x&sort[]=y'
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('role="status">21 résultats')

      get '/demarches?page=99999999999999999999999'
      expect(response).to have_http_status(:ok)
      expect(response.body.scan('class="demarche-card').size).to eq(1)
    end
  end

  describe 'GET /demarches, ordre du catalogue' do
    before do
      { 'Zoo' => nil, 'eau' => nil, 'Écoles' => nil, 'Éclairage' => 2, 'Accueil' => 2, 'Bus' => 1 }.each do |nom, ordre|
        Demarche.create!(nom:, ordre:, slug: nom.parameterize, visible: true, description_courte: 'Transport')
      end
    end

    def titres = response.parsed_body.css('.demarche-card h3').map { it.text.squish }

    it 'montre d’abord les rangs croissants, puis les fiches sans rang par ordre alphabétique, accents et majuscules ignorés' do
      get demarches_path

      expect(titres).to eq(%w[Bus Accueil Éclairage eau Écoles Zoo])
    end

    it 'garde l’ordre de l’équipe avec une recherche par mot-clé' do
      get demarches_path(q: 'transport')

      expect(titres).to eq(%w[Bus Accueil Éclairage eau Écoles Zoo])
    end

    it 'trie par ordre alphabétique, rangs ignorés' do
      get demarches_path(sort: 'nom')

      expect(titres).to eq(%w[Accueil Bus eau Éclairage Écoles Zoo])
    end

    it 'propose la pertinence par défaut, l’ordre alphabétique et les dates' do
      get demarches_path

      options = response.parsed_body.css('select#sort option').map { [it.text, it['value']] }
      expect(options).to eq([['Pertinence', ''], ['Ordre alphabétique', 'nom'],
                             ['Date de création', '-created'], ['Dernière mise à jour', '-last_modified']])
    end
  end

  describe 'GET /demarches/:slug' do
    it 'rend la démarche visible' do
      Demarche.create!(nom: 'Tarification cantine scolaire à 1€', slug: 'tarification-cantine-scolaire-a-1eur',
        visible: true)

      get demarche_path('tarification-cantine-scolaire-a-1eur')

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Tarification cantine scolaire à 1€')
    end

    it 'renvoie 404 pour une démarche non visible' do
      Demarche.create!(nom: 'Brouillon', slug: 'brouillon', visible: false)

      get demarche_path('brouillon')

      expect(response).to have_http_status(:not_found)
    end

    it 'demande en bas de page si la fiche a été utile, et propose d’écrire ce qui manque' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)

      get demarche_path('cantine')
      avis = Capybara.string(response.body).find('[data-controller="avis-page"]')

      expect(avis).to have_css('h2', text: 'Cette page vous a-t-elle été utile ?')
      expect(avis.all('label').map { it.text.strip }).to eq(%w[Non Moyennement Oui])
      expect(avis).to have_button('Envoyer mon avis', disabled: true)
      expect(avis).to have_link('Dites-nous ce qui manque', href: contact_path('donner-son-avis', demarche: 'cantine'),
        visible: :all)
      expect(avis).to have_link('Écrivez-nous', href: contact_path('donner-son-avis', demarche: 'cantine'), visible: :all)
    end

    it 'renvoie depuis le sommaire vers l’avis en bas de la fiche' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)

      get demarche_path('cantine')
      page = Capybara.string(response.body)
      lien = page.find('nav.fr-summary').find_link('Donner votre avis sur cette page')

      expect(page).to have_css("#{lien['href']} h2", text: 'Cette page vous a-t-elle été utile ?')
      expect(lien['data-matomo-action']).to eq("Aller à l'avis sur la page")
    end

    it 'prépare pour Matomo le choix d’utilité de la fiche' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)

      get demarche_path('cantine')
      avis = Capybara.string(response.body).find('[data-controller="avis-page"]')

      expect(avis['data-matomo-zone']).to eq('Avis sur la page')
      expect(avis['data-matomo-contexte']).to eq('Démarche : Cantine')
    end

    it 'propose d’écrire son avis quand le JavaScript ne tourne pas' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)

      get demarche_path('cantine')
      avis = Capybara.string(response.body).find('[data-controller="avis-page"]')
      page_contact = avis.find_link('Dites-nous ce qui manque', visible: :all)['href']

      expect(avis.find('noscript', visible: :all)).to have_link('Écrivez-nous', href: page_contact, visible: :all)
    end

    it 'garde « Aucun contenu actuellement » sans bouton « Lire plus » quand Contexte et Cadre juridique sont vides' do
      Demarche.create!(nom: 'Vide', slug: 'vide', visible: true)

      get demarche_path('vide')

      expect(response.body.scan('Aucun contenu actuellement').size).to eq(2)
      expect(response.body).not_to include('Lire plus')
    end

    it 'dit par qui la démarche est gérée, comme le filtre « Démarches gérées par »' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true,
        types_acteurs: [TypeActeur.create!(nom: 'Départements'), TypeActeur.create!(nom: 'Communes')])

      get demarche_path('cantine')

      expect(response.body).to include('Gérée par les <b>Communes</b> et <b>Départements</b>')
    end

    it 'dit à qui la démarche est destinée, comme le filtre « Démarches à destination des »' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true,
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager')])

      get demarche_path('cantine')

      expect(response.body).to include('Démarche à destination des <b>Particuliers</b>')
    end

    it 'dit « Gérée par Tous les acteurs publics », sans article' do
      Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true,
        types_acteurs: [TypeActeur.create!(nom: 'Tous les acteurs publics')])

      get demarche_path('cantine')

      expect(response.body).to include('Gérée par <b>Tous les acteurs publics</b>')
    end

    it 'renvoie 404 pour un slug inconnu' do
      get demarche_path('nexiste-pas')

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'contenu de la page' do
    before do
      demarche = Demarche.create!(nom: 'Tarification cantine scolaire à 1€', icone: '🥣',
        slug: 'tarification-cantine-scolaire-a-1eur', visible: true,
        cree_le: Time.zone.parse('2025-09-29'), modifie_le: Time.zone.parse('2026-08-26'),
        description_courte: 'Communes, simplifiez la mise en œuvre du dispositif.',
        contexte: 'Une grille tarifaire **progressive** est requise.',
        cadre_juridique: 'Voir [R.531-52](https://legifrance.gouv.fr/codes/article_lc/LEGIARTI000039036672).',
        vocabulaires: [Vocabulaire.create!(nom: 'Particuliers', slug: 'particuliers', categorie: 'usager'),
                       Vocabulaire.create!(nom: 'Dites-le-nous une fois', slug: 'dites-le-nous-une-fois', categorie: 'type_simplification')],
        types_acteurs: [TypeActeur.create!(nom: 'Communes et groupements de communes')])

      bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', visible: true,
        slug: 'bouquet-api-particulier', uid_datagouv: 'bouquet1', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')],
        url_demande_acces: 'https://datapass.api.gouv.fr/api-particulier', vocabulaires: [vocabulaires(:type_api)],
        datagouv_titre: 'Bouquet API Particulier (data.gouv)', datagouv_acces: 'restricted',
        datagouv_acces_acteurs_publics: 'yes', datagouv_logo: 'https://avatars.test/dinum-100.png')
      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api', uid_datagouv: '672cf982fcc8065be6e66f54')
      logiciel = Solution.create!(nom: 'Acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true,
        slug: 'acheteza', vocabulaires: [vocabulaires(:type_profil_acheteur), vocabulaires(:type_portail_agent)])

      api_statut = Solution.create!(nom: 'API Statut étudiant', categorie: 'api')
      autre_demarche = Demarche.create!(nom: 'Bourse', slug: 'bourse', visible: true)

      Integration.create!(integratrice: bouquet, integree: api_qf, type_integration: 'expose')
      Integration.create!(integratrice: bouquet, integree: api_statut, type_integration: 'expose')

      Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true,
        donnees_utiles: '- quotient familial CAF ou MSA', parametres_a_saisir: 'État civil')
      brouillon = Solution.create!(nom: 'Reco brouillon', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      Recommandation.create!(demarche:, solution: brouillon, niveau: :niveau_2, visible: false)
      Recommandation.create!(demarche:, solution: api_qf, niveau: :niveau_1, ordre: 1, visible: true,
        description: 'Le quotient familial du mois courant.')
      Recommandation.create!(demarche:, solution: api_statut, niveau: :niveau_1, ordre: 2, visible: true)
      Recommandation.create!(demarche: autre_demarche, solution: api_statut, niveau: :niveau_2)
      Integration.create!(integratrice: logiciel, integree: api_qf, type_integration: 'consomme',
        statut: '✅ en production', demarches: [demarche])
      Integration.create!(integratrice: logiciel, integree: api_statut, type_integration: 'consomme',
        statut: '✅ en production', demarches: [autre_demarche])

      get demarche_path('tarification-cantine-scolaire-a-1eur')
    end

    def zone_matomo(element) = element.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone']

    it 'prépare pour Matomo l’ouverture de l’accès direct, l’étiquette API et les sorties vers data.gouv' do
      page = Capybara.string(response.body)

      expect(page.find('[data-controller~="affichage-personnalise"]')['data-matomo-contexte']).to eq('Tarification cantine scolaire à 1€')
      acces_direct = page.find_button("Par l'API directement")
      expect(zone_matomo(acces_direct)).to eq("Cas d'usage › Recommandation")
      expect(acces_direct['data-matomo-action']).to eq("Ouvrir l'accès direct")
      expect(acces_direct['data-matomo-nom']).to eq('Bouquet API Particulier [API, restreint public, publique]')
      etiquette = page.find_button('API et jeux de données')
      expect(zone_matomo(etiquette)).to eq("Cas d'usage › Affichage personnalisé")
      expect(etiquette['data-matomo-action']).to eq('Choisir un affichage')
      expect(etiquette['data-matomo-nom']).to eq('API et jeux de données')
      carte = page.find_link('Bouquet API Particulier (data.gouv)')
      expect(zone_matomo(carte)).to eq("Cas d'usage › Recommandation › Accès direct")
      expect(carte['data-matomo-nom']).to eq('Bouquet API Particulier (data.gouv) [API, restreint public, publique]')
      documentation = page.find_link('Documentation', match: :first)
      expect(documentation['data-matomo-action']).to eq("Ouvrir la fiche data.gouv d'un endpoint")
      expect(documentation['data-matomo-nom']).to eq('API Quotient familial [API]')
      tableau = page.find('.tableau-integratrices', match: :first)
      expect(tableau['data-matomo-zone']).to eq("Cas d'usage › Tableau comparatif")
      expect(tableau.find_link('data.gouv.fr', match: :first)['data-matomo-action']).to eq('Ouvrir la fiche data.gouv')
    end

    it 'prépare pour Matomo chaque geste de la page, rangé dans sa zone' do
      page = Capybara.string(response.body)

      expect(page.all('button.fr-tag').map { [it['data-matomo-action'], it['data-matomo-nom']] })
        .to eq([['Choisir un affichage', 'API et jeux de données'],
                ['Choisir un affichage', 'Logiciels métiers « clé en main »'],
                ['Choisir un affichage', 'Sites de consultation des données']])
      expect(page.find_button('Affichage personnalisé', visible: :all)['data-matomo-action'])
        .to eq("Rouvrir l'affichage personnalisé")
      onglet = page.find('button[role="tab"]', text: 'Données disponibles')
      expect([zone_matomo(onglet), onglet['data-matomo-action'], onglet['data-matomo-nom']])
        .to eq(["Cas d'usage › Onglets", 'Afficher un onglet', 'Données disponibles et utiles'])
      lire_plus = page.find('button', text: 'Lire plus : Contexte', visible: :all)
      expect([zone_matomo(lire_plus), lire_plus['data-matomo-action'], lire_plus['data-matomo-nom']])
        .to eq(["Cas d'usage › Contexte", 'Lire plus', 'Contexte'])
      demande = page.find_link("Demander un accès pour ce cas d'usage")
      expect([demande['data-matomo-action'], demande['data-matomo-nom']])
        .to eq(['Demander un accès', 'Bouquet API Particulier [API, restreint public, publique]'])
      moyens = page.all('.fr-accordion__btn[data-matomo-action^="Ouvrir « "]')
      expect(moyens.pluck('data-matomo-nom').uniq).to eq(['Bouquet API Particulier [API, restreint public, publique]'])
      expect(page.find('select#tri-solutions-integratrices')['data-matomo-action']).to eq('Trier les solutions')
      expect(page.find('fieldset.fr-segmented')['data-matomo-action']).to eq('Changer de vue')
      categorie = page.first('.section-depliable__bouton')
      expect([categorie['data-matomo-action'], categorie['data-matomo-fermeture']])
        .to eq(['Déplier une catégorie', 'Replier une catégorie'])
    end

    it 'prépare pour Matomo l’ouverture de toutes les fiches solution, avec leur type' do
      page = Capybara.string(response.body)

      fiche = page.find_link('Plus d\'informations sur Bouquet API Particulier')
      expect(fiche['data-matomo-action']).to eq('Ouvrir la fiche solution API-jdd')
      expect(fiche['data-matomo-nom']).to eq('Bouquet API Particulier [API, restreint public, publique]')
      logiciel = page.find_link('Voir la fiche Acheteza', match: :first)
      expect(logiciel['data-matomo-action']).to eq('Ouvrir la fiche solution')
      expect(logiciel['data-matomo-nom']).to eq('Acheteza [Logiciel métier]')
    end

    it 'donne à la recherche d’endpoints le nom de la solution pour Matomo' do
      tableau = Capybara.string(response.body).find('[data-controller="endpoints"]')

      expect(tableau['data-endpoints-solution-value']).to eq('Bouquet API Particulier')
    end

    it 'montre l’icône du titre sans la faire lire : titre de la page, h1 et fil d’Ariane' do
      titre = 'Démarche - Tarification cantine scolaire à 1€ | Simplifions.data.gouv.fr'
      expect(response.parsed_body.at_css('title').text).to eq(titre)
      expect(response.parsed_body.at_css('meta[property="og:title"]')['content']).to eq(titre)
      [response.parsed_body.at_css('h1'), response.parsed_body.at_css('.fr-breadcrumb [aria-current=page]')].each do |noeud|
        expect(noeud.at_css('[aria-hidden=true]').text).to eq('🥣')
        expect(lu_a_voix_haute(noeud)).to eq('Tarification cantine scolaire à 1€')
      end
    end

    it 'garde à l’écran les icônes ✍️ 💡 ✒️ et celle du titre, sans les lire à voix haute' do
      site = Solution.create!(nom: 'Portail agents', categorie: 'site_de_consultation', visible: true, slug: 'portail-agents')
      Integration.create!(integratrice: site, integree: Solution.find_by!(nom: 'API Quotient familial'), type_integration: 'consomme',
        statut: '✅ en production', demarches: [Demarche.find_by!(slug: 'tarification-cantine-scolaire-a-1eur')])

      get demarche_path('tarification-cantine-scolaire-a-1eur')

      icones = %w[🥣 ✍️ 💡 ✒️]
      vu = response.parsed_body.text
      lu = lu_a_voix_haute(response.parsed_body.at_css('body'))
      expect(icones.select { vu.include?(it) }).to eq(icones)
      expect(icones.select { lu.include?(it) }).to be_empty
    end

    it 'rend l’en-tête et la sidebar' do
      expect(response.body).to include('🥣')
      expect(response.body).to include('Communes, simplifiez la mise en œuvre du dispositif.')
      expect(response.body).to include('Particuliers')
      expect(response.body).to include('Communes et groupements de communes')
      expect(response.body).to include('Direction interministérielle du numérique')
      expect(response.body).to include('href="/contact/modifier-cas-usage?demarche=tarification-cantine-scolaire-a-1eur"')
      expect(response.body).to include('href="/#redaction-contenu"')
      expect(response.parsed_body.text).to include('proposer vos modifications de cette démarche')
      expect(response.body).not_to include('demarches-simplifiees.fr')
    end

    it 'fait sauter les liens du sommaire dans la page, sans visite Turbo qui la recharge' do
      liens = response.parsed_body.css('nav.fr-summary a[href^="#"]')

      expect(liens).not_to be_empty
      expect(liens).to all(satisfy { it.ancestors('[data-turbo="false"]').any? })
    end

    it 'garde un bouton « Proposer une modification » toujours visible, sans liens éparpillés' do
      bouton = response.parsed_body.at_css('a.bouton-proposer-modification')
      expect(bouton['target']).to eq('_blank')
      expect(bouton.at_css('.fr-hidden.fr-unhidden-sm').text).to eq('Proposer une modification')
      expect(bouton.at_css('.fr-hidden-sm').text).to eq('Une modification ?')
      expect(bouton.at_css('.fr-sr-only').text).to eq(' - nouvelle fenêtre')
      expect(response.parsed_body.at_css("##{bouton['aria-describedby']}[role=tooltip]").text)
        .to eq('Le contenu de Simplifions.data est collaboratif, si vous avez repéré une erreur ou un manque, écrivez-nous.')
      expect(bouton['href']).to eq('/contact/modifier-cas-usage?demarche=tarification-cantine-scolaire-a-1eur')
      expect(response.parsed_body.css('a[href="#modification-contenu"]')).to be_empty
    end

    it 'rend les sections contexte et cadre juridique en markdown' do
      expect(response.body).to include('<strong>progressive</strong>')
      expect(response.body).to include('href="https://legifrance.gouv.fr/codes/article_lc/LEGIARTI000039036672"')
    end

    it 'prépare Contexte à être replié derrière « Lire plus », texte entier sans JavaScript' do
      page = Capybara.string(response.body)

      expect(page).to have_css('#contexte-texte', text: 'progressive')
      expect(page).to have_no_css('#contexte-texte.lire-plus--replie')
      expect(page).to have_css("button.fr-link.fr-icon-arrow-down-s-line.fr-hidden[aria-expanded='false'][aria-controls='contexte-texte']",
        text: 'Lire plus')
    end

    it 'prépare Cadre juridique à être replié derrière « Lire plus », texte entier sans JavaScript' do
      page = Capybara.string(response.body)

      expect(page).to have_css('#cadre-juridique-texte', text: 'R.531-52')
      expect(page).to have_no_css('#cadre-juridique-texte.lire-plus--replie')
      expect(page).to have_css("button.fr-link.fr-icon-arrow-down-s-line.fr-hidden[aria-expanded='false'][aria-controls='cadre-juridique-texte']",
        text: 'Lire plus')
    end

    it 'rend un bloc « Données disponibles » par recommandation de niveau 2 visible, même si un niveau 1 est visible' do
      expect(response.body.scan('Via «').size).to eq(1)
      expect(response.body).not_to include('Reco brouillon')
      expect(response.body).to include('Bouquet API Particulier')
      expect(response.body).to include('quotient familial CAF ou MSA')
      expect(response.body).to include('État civil')
      expect(response.body)
        .to include('href="https://datapass.api.gouv.fr/api-particulier"')
    end

    it 'rend la matrice des moyens d’accès, accordéons vides grisés' do
      expect(response.body).to include('Acheteza')
      expect(response.body).to include('Sans développement')
      expect(response.body.scan('Aucune solution référencée').size).to eq(2)
    end

    it 'rend chaque intégratrice en carte : titre vers la fiche, types de solution, données utiles intégrées et cochées pour la démarche' do
      carte = Capybara.string(response.body).find('#donnees-disponibles .solution-integratrice-card', text: 'Acheteza')

      expect(carte).to have_link('Acheteza', href: '/solutions/acheteza')
      expect(carte).to have_link('Voir la fiche Acheteza', href: '/solutions/acheteza')
      expect(carte).to have_text('Portail agent • Profil acheteur')
      expect(carte).to have_css('.indicator--yellow', text: '1/2')
      expect(carte).to have_text('API « Bouquet API Particulier »')
      expect(carte[:class]).not_to include('fr-enlarge-link')
    end

    it 'propose « Plus d’informations » vers la fiche de la solution recommandée, avant la demande d’accès' do
      expect(Capybara.string(response.body)).to have_css('a.fr-btn.fr-btn--secondary[href="/solutions/bouquet-api-particulier"]',
        text: "Plus d'informations sur Bouquet API Particulier")
      expect(response.body.index('Plus d&#39;informations sur')).to be < response.body.index('Demander un accès pour ce cas')
    end

    it 'fait pointer les intégratrices de la matrice vers leur page solution' do
      expect(response.body).to include('href="/solutions/acheteza"')
    end

    it 'affiche les dates de création et de modification en français' do
      expect(response.body).to match(%r{le <time[^>]*>29 septembre 2025\.</time>})
      expect(response.body).to match(%r{Modifié le <time[^>]*>26 août 2026\.</time>})
    end

    it 'date la modification à l’heure de Paris, lendemain d’une modification à 23 h 30 UTC' do
      Demarche.create!(nom: 'Aides', slug: 'aides', visible: true, modifie_le: Time.utc(2026, 8, 26, 23, 30))
      get '/demarches/aides'
      expect(response.body).to include('Modifié le <time datetime="2026-08-27T01:30:00+02:00">27 août 2026.</time>')
    end

    it 'liste les API et données utiles du niveau 1 avec leurs descriptions, filtrables' do
      expect(response.body).to include('API Quotient familial')
      expect(response.body).to include('Le quotient familial du mois courant.')
      expect(response.body).to match(%r{<h6[^>]*>\s*<a[^>]*dataservices/bouquet1})
      expect(response.body).to include('Bouquet API Particulier (data.gouv)')
      expect(response.body).to include('API restreinte · accessible aux acteurs publics')
      expect(response.body).to include('src="https://avatars.test/dinum-100.png"')
      expect(response.body).to include('https://www.data.gouv.fr/fr/dataservices/672cf982fcc8065be6e66f54')
      expect(response.body).to include('Filtrer les endpoints')
    end

    it 'réserve au filtre des endpoints une annonce vide au chargement, pour le lecteur d’écran' do
      annonce = response.parsed_body.at_css('[data-controller=endpoints] [role=status]')
      expect(annonce.text).to be_empty
    end
  end

  describe 'carte d’une intégratrice d’une seule donnée utile' do
    it 'montre une coche verte au lieu de 1/1' do
      demarche = Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true)
      api_bodacc = Solution.create!(nom: 'API BODACC', categorie: 'api')
      bouquet = Solution.create!(nom: 'Bouquet API Entreprise', categorie: 'brique_logicielle',
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      Integration.create!(integratrice: bouquet, integree: api_bodacc, type_integration: 'expose')
      logiciel = Solution.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true)
      Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true)
      Recommandation.create!(demarche:, solution: api_bodacc, niveau: :niveau_1, visible: true)
      Integration.create!(integratrice: logiciel, integree: api_bodacc, type_integration: 'consomme',
        statut: '✅ en production', demarches: [demarche])

      get demarche_path('marches-publics')

      carte = Capybara.string(response.body).find('#donnees-disponibles .solution-integratrice-card', text: 'Acheteza')
      expect(carte).to have_css('.indicator--green.fr-icon-check-line')
      expect(carte).to have_text('API intégrée')
      expect(carte).to have_no_text('1/1 API « Bouquet API Entreprise »')
    end
  end

  describe 'fenêtre des données intégrées ouverte depuis une carte' do
    before do
      demarche = Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true)
      dinum = Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')
      entreprise = Solution.create!(nom: 'Bouquet API Entreprise', categorie: 'brique_logicielle', organisations: [dinum])
      particulier = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [dinum])
      bodacc = Solution.create!(nom: 'API BODACC', categorie: 'api', uid_datagouv: 'bodacc1',
        datagouv_acces: 'open', datagouv_organisation: 'DILA')
      bio = Solution.create!(nom: 'API professionnels BIO', categorie: 'api')
      qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      en_attente = Solution.create!(nom: 'API pas encore publiée', categorie: 'api')
      [bodacc, bio, en_attente].each { Integration.create!(integratrice: entreprise, integree: it, type_integration: 'expose') }
      Integration.create!(integratrice: particulier, integree: qf, type_integration: 'expose')
      Recommandation.create!(demarche:, solution: entreprise, niveau: :niveau_2, visible: true, ordre: 1)
      Recommandation.create!(demarche:, solution: particulier, niveau: :niveau_2, visible: true, ordre: 2)
      [bodacc, bio, qf].each { Recommandation.create!(demarche:, solution: it, niveau: :niveau_1, visible: true) }
      Recommandation.create!(demarche:, solution: en_attente, niveau: :niveau_1, brouillon: { 'visible' => '1' })

      acheteza = Solution.create!(nom: 'Acheteza', slug: 'acheteza', categorie: 'logiciel_metier_cle_en_main', visible: true,
        organisations: [Organisation.create!(nom: 'Éditeur SAS', public_ou_prive: 'Privé')])
      [bodacc, qf].each do |api|
        Integration.create!(integratrice: acheteza, integree: api, type_integration: 'consomme',
          statut: '✅ en production', demarches: [demarche])
      end
      cocher_avant_la_regle(demarche, Integration.create!(integratrice: acheteza, integree: en_attente, type_integration: 'consomme', statut: '✅ en production'))
      Integration.create!(integratrice: acheteza, integree: bio, type_integration: 'consomme',
        statut: '⚙️ en développement', demarches: [demarche])
      sirene = Solution.create!(nom: 'API Sirene', categorie: 'api')
      Recommandation.create!(demarche:, solution: sirene, niveau: :niveau_2, visible: true, ordre: 3)
      Integration.create!(integratrice: acheteza, integree: sirene, type_integration: 'consomme',
        statut: '✅ en production', demarches: [demarche])
      inclusion = Solution.create!(nom: 'API Marché de l’inclusion', categorie: 'api')
      Recommandation.create!(demarche:, solution: inclusion, niveau: :niveau_2, visible: true, ordre: 4)

      get demarche_path('marches-publics')
    end

    let(:page) { Capybara.string(response.body) }

    def oeil(recommandee)
      page.find('.reco-card', text: /Via «\s+#{recommandee}\s+»/).find('button', text: 'Voir les données intégrées par Acheteza')
    end

    def fenetre(recommandee) = ouvrir(page.find("dialog.fr-modal##{oeil(recommandee)['aria-controls']}", visible: :all))
    def texte(recommandee) = fenetre(recommandee).text(:all).squish

    it 'ouvre une fenêtre par carte' do
      fenetres = ['Bouquet API Entreprise', 'Bouquet API Particulier', 'API Sirene'].map { fenetre(it)[:id] }

      expect(fenetres.uniq.size).to eq(3)
      expect(page).to have_css('dialog.fr-modal', count: 4, visible: :all)
    end

    it 'laisse hors de la page la liste des données intégrées, chargée à l’ouverture de la fenêtre' do
      fenetre = page.find("dialog.fr-modal##{oeil('Bouquet API Entreprise')['aria-controls']}", visible: :all)

      expect(fenetre.text(:all)).not_to include('API BODACC')
      expect(ouvrir(fenetre).text(:all).squish).to include('API BODACC : intégrée')
      expect(response.headers['X-Robots-Tag']).to eq('noindex')
    end

    it 'ne sert la liste que pour une solution et une carte publiées du cas d’usage' do
      acheteza = Solution.find_by!(nom: 'Acheteza')
      bodacc = Recommandation.joins(:solution).find_by!(solutions: { nom: 'API BODACC' })
      entreprise = Recommandation.joins(:solution).find_by!(solutions: { nom: 'Bouquet API Entreprise' })

      [donnees_integrees_demarche_path('marches-publics', Solution.find_by!(nom: 'Bouquet API Particulier').id),
       donnees_integrees_demarche_path('marches-publics', acheteza.id, recommandation: bodacc.id)].each do |chemin|
        get chemin
        expect(response).to have_http_status(:not_found), chemin
      end
      get donnees_integrees_demarche_path('marches-publics', acheteza.id, recommandation: entreprise.id)
      expect(response).to have_http_status(:ok)
    end

    it 'ne sert pas la liste avec la carte d’un autre cas d’usage' do
      aides = Demarche.create!(nom: 'Aides publiques', slug: 'aides-publiques', visible: true)
      acheteza = Solution.find_by!(nom: 'Acheteza')
      carte_des_aides = Recommandation.create!(demarche: aides, solution: Solution.find_by!(nom: 'API BODACC'), niveau: :niveau_2, visible: true, ordre: 1)
      Integration.find_by!(integratrice: acheteza, integree: carte_des_aides.solution).update!(demarches: [aides])

      get donnees_integrees_demarche_path('aides-publiques', acheteza.id, recommandation: carte_des_aides.id)
      expect(response).to have_http_status(:ok)
      get donnees_integrees_demarche_path('marches-publics', acheteza.id, recommandation: carte_des_aides.id)
      expect(response).to have_http_status(:not_found)
    end

    it 'dit en français dans la fenêtre que sa liste n’a pas pu se charger, le cas d’usage masqué entre-temps' do
      cadre = page.find("dialog.fr-modal##{oeil('Bouquet API Entreprise')['aria-controls']} turbo-frame", visible: :all)
      Demarche.find_by!(slug: 'marches-publics').update!(visible: false)

      get cadre['src']

      expect(response).to have_http_status(:not_found)
      expect(Capybara.string(response.body).find("turbo-frame##{cadre[:id]}")).to have_text('La liste des données intégrées n’a pas pu se charger.')
    end

    it 'reprend le haut de la carte : compteur de la recommandation puis total du cas d’usage' do
      expect(fenetre('Bouquet API Entreprise')).to have_css('h2', text: 'Acheteza', visible: :all)
      expect(texte('Bouquet API Entreprise')).to include('Solution privée | Éditeur SAS')
        .and include('1/2 API « Bouquet API Entreprise » intégrées par cette solution, utiles pour la démarche « Marchés publics »')
        .and include('Sur l’ensemble du cas d’usage : 3/5 API et jeux de données utiles intégrés.')
    end

    it 'reprend la coche d’une carte à une seule donnée utile, puis le total' do
      expect(fenetre('Bouquet API Particulier')).to have_css('.indicator--green.fr-icon-check-line', visible: :all)
      expect(texte('Bouquet API Particulier')).to include('« Bouquet API Particulier » est intégrée par cette solution')
        .and include('Sur l’ensemble du cas d’usage : 3/5')
      expect(texte('Bouquet API Particulier')).not_to include('1/1 API')
    end

    it 'compte une API recommandée seule pour une donnée utile, cochée sur sa carte' do
      carte = oeil('API Sirene').ancestor('.solution-integratrice-card')

      expect(carte).to have_css('.indicator--green.fr-icon-check-line')
      expect(carte).to have_text('API intégrée')
      expect(texte('API Sirene')).to include('« API Sirene » est intégrée par cette solution')
    end

    it 'groupe les données par bouquet, les API seules ensemble, chaque groupe avec son compte' do
      expect(texte('Bouquet API Entreprise')).to include('Bouquet API Entreprise (1/2)')
        .and include('Bouquet API Particulier (1/1)')
        .and include('Autres API et jeux de données (1/2)')
      expect(texte('Bouquet API Entreprise')).to include('API Sirene : intégrée').and include('API Marché de l’inclusion : non intégrée')
    end

    it 'montre en tête d’un groupe le même compte que la carte de sa donnée recommandée' do
      carte = oeil('Bouquet API Entreprise').ancestor('.solution-integratrice-card')
      compte = carte.find('.solution-integratrice-card__couverture > .integration-indicator__count').text

      expect(texte('Bouquet API Entreprise')).to include("Bouquet API Entreprise (#{compte})")
    end

    it 'compte au total les coches sur les lignes' do
      lignes = fenetre('Bouquet API Entreprise').all('li', visible: :all).map { it.text(:all) }

      expect(lignes.size).to eq(5)
      expect(lignes.count { it.include?(': intégrée') }).to eq(3)
    end

    it 'coche chaque donnée utile intégrée, avec son détail data.gouv, sans la donnée qui attend sa publication' do
      fenetre = fenetre('Bouquet API Entreprise')

      expect(texte('Bouquet API Entreprise')).to include('API BODACC : intégrée')
        .and include('API professionnels BIO : non intégrée')
        .and include('API Quotient familial : intégrée')
      expect(fenetre.find('li', text: 'API BODACC', visible: :all).text(:all)).to include('API ouverte').and include('DILA')
      expect(fenetre).to have_link('Voir sur data.gouv.fr API BODACC - nouvelle fenêtre', href: 'https://www.data.gouv.fr/fr/dataservices/bodacc1', visible: :all)
      expect(response.body).not_to include('API pas encore publiée')
    end

    it 'prépare pour Matomo la sortie vers data.gouv depuis la fenêtre, avec son accès, dans la zone de la fenêtre' do
      modale = fenetre('Bouquet API Entreprise')
      lien = modale.find_link('Voir sur data.gouv.fr API BODACC - nouvelle fenêtre', visible: :all)

      expect(modale['data-matomo-zone']).to eq("Cas d'usage › Modale données intégrées")
      expect(modale['data-matomo-contexte']).to eq('Marchés publics')
      expect(lien['data-matomo-action']).to eq('Ouvrir la fiche data.gouv')
      expect(lien['data-matomo-nom']).to eq('API BODACC [API, ouvert]')
    end

    it 'prépare pour Matomo l’œil, les dépliages et la proposition de modification de la fenêtre' do
      expect(oeil('Bouquet API Entreprise')['data-matomo-action']).to eq('Voir les données intégrées')
      modale = fenetre('Bouquet API Entreprise')
      expect(modale.all('summary', visible: :all).filter_map { it['data-matomo-action'] }.uniq)
        .to eq(['Déplier un groupe de données', 'Déplier une donnée'])
      expect(modale.find('summary[data-matomo-nom^="API BODACC"]', visible: :all)['data-matomo-nom']).to eq('API BODACC [API, ouvert]')
      expect(modale.find_link('proposer une modification du contenu - nouvelle fenêtre', visible: :all)['data-matomo-action'])
        .to eq('Proposer une modification (données intégrées)')
    end

    it 'replie le détail d’une donnée derrière sa ligne, qui s’ouvre et se referme au clic' do
      ligne = fenetre('Bouquet API Entreprise').find('li', text: 'API BODACC', visible: :all)
      bascule = ligne.find('details > summary', visible: :all).text(:all).squish

      expect(bascule).to eq('API BODACC : intégrée')
      expect(ligne.text(:all)).to include('API ouverte').and include('Producteur : DILA').and include('Voir sur data.gouv.fr')
    end

    it 'montre sur la carte le compte de sa recommandation et le total, comme sa fenêtre' do
      carte = oeil('Bouquet API Entreprise').ancestor('.solution-integratrice-card').text.squish

      expect(carte).to include('1/2 API « Bouquet API Entreprise »')
        .and include('3/5 API ou jeux de données au total pour ce cas d’usage')
    end
  end

  describe 'bouquet recommandé qui n’expose aucune API' do
    it 'n’a pas de compteur sur ses cartes et sort du total du cas d’usage' do
      demarche = Demarche.create!(nom: 'Authentification d’un particulier', slug: 'authentification-particulier', visible: true)
      etat = Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')
      franceconnect = Solution.create!(nom: 'FranceConnect', categorie: 'brique_logicielle', organisations: [etat])
      nc_connect = Solution.create!(nom: 'NC Connect', categorie: 'brique_logicielle', organisations: [etat])
      api_franceconnect = Solution.create!(nom: 'API FranceConnect', categorie: 'api')
      Integration.create!(integratrice: franceconnect, integree: api_franceconnect, type_integration: 'expose')
      Recommandation.create!(demarche:, solution: franceconnect, niveau: :niveau_2, visible: true, ordre: 1)
      Recommandation.create!(demarche:, solution: nc_connect, niveau: :niveau_2, visible: true, ordre: 2)
      Recommandation.create!(demarche:, solution: api_franceconnect, niveau: :niveau_1, visible: true)
      civil = Solution.create!(nom: 'CIVIL Enfance', slug: 'civil-enfance', categorie: 'logiciel_metier_cle_en_main', visible: true)
      [api_franceconnect, nc_connect].each do |integree|
        Integration.create!(integratrice: civil, integree:, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      end

      get demarche_path('authentification-particulier')

      page = Capybara.string(response.body)
      carte_nc_connect = page.find('.reco-card', text: /Via «\s+NC Connect\s+»/).find('.solution-integratrice-card')
      expect(carte_nc_connect).to have_no_css('.solution-integratrice-card__couverture > .integration-indicator__count')
      expect(carte_nc_connect.text.squish).to include('1/1 API ou jeux de données au total pour ce cas d’usage')
      fenetres = page.all('dialog.fr-modal', visible: :all).map { ouvrir(it).text(:all).squish }.join
      expect(fenetres).to include('API FranceConnect : intégrée')
      expect(fenetres).not_to include('NC Connect : non intégrée')
    end
  end

  describe 'carte d’une solution qui fournit des systèmes d’information sources' do
    before do
      demarche = Demarche.create!(nom: 'Actes d’état civil', slug: 'actes-detat-civil', visible: true)
      dinum = Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')
      comedec = Solution.create!(nom: 'COMEDEC', categorie: 'brique_logicielle', organisations: [dinum])
      naissance = Solution.create!(nom: 'Actes de naissance', categorie: 'systeme_source')
      deces = Solution.create!(nom: 'Actes de décès', categorie: 'systeme_source')
      mixte = Solution.create!(nom: 'Bouquet mixte', categorie: 'brique_logicielle', organisations: [dinum])
      api_rne = Solution.create!(nom: 'API RNE', categorie: 'api')
      mentions = Solution.create!(nom: 'Mentions', categorie: 'systeme_source')
      entreprise = Solution.create!(nom: 'Bouquet API Entreprise', categorie: 'brique_logicielle', organisations: [dinum])
      bodacc = Solution.create!(nom: 'API BODACC', categorie: 'api')
      { comedec => [naissance, deces], mixte => [api_rne, mentions], entreprise => [bodacc] }.each do |bouquet, donnees|
        Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true)
        donnees.each do |donnee|
          Integration.create!(integratrice: bouquet, integree: donnee, type_integration: 'expose')
          Recommandation.create!(demarche:, solution: donnee, niveau: :niveau_1, visible: true)
        end
      end
      cityviz = Solution.create!(nom: 'Cityviz', slug: 'cityviz', categorie: 'logiciel_metier_cle_en_main', visible: true)
      [naissance, deces].each do |source|
        Integration.create!(integratrice: cityviz, integree: source, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      end
      logitud = Solution.create!(nom: 'Logitud', slug: 'logitud', categorie: 'logiciel_metier_cle_en_main', visible: true)
      Integration.create!(integratrice: logitud, integree: naissance, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      passerelle = Solution.create!(nom: 'Passerelle', slug: 'passerelle', categorie: 'brique_logicielle', visible: true)
      Integration.create!(integratrice: passerelle, integree: naissance, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      Integration.create!(integratrice: logitud, integree: passerelle, type_integration: 'consomme', statut: '✅ en production')

      get demarche_path('actes-detat-civil')
    end

    let(:page) { Capybara.string(response.body) }

    def carte(recommandee) = page.find('.reco-card', text: /Via «\s+#{recommandee}\s+»/)

    it 'parle de systèmes d’information sources, jamais d’endpoints' do
      comedec = carte('COMEDEC')

      expect(comedec).to have_text('Par cette solution directement')
      expect(comedec).to have_text('Systèmes d’information sources utiles pour ce cas d’usage')
      expect(comedec).to have_field('Filtrer les systèmes d’information sources')
      expect(comedec).to have_css('th', text: 'Systèmes d’information sources utiles')
      expect(comedec).to have_text('Aucun système d’information source ne correspond à votre recherche.', normalize_ws: true)
      expect(comedec.text(:all)).to include('Ce système d’information source est identifié comme utile pour ce cas d’usage.')
      expect(comedec.text(:all)).not_to match(/endpoint/i)
      expect(comedec.find('[data-controller=endpoints]')['data-endpoints-unite-value']).to eq('système d’information source')
    end

    it 'compte des données sous les logiciels et dans leur fenêtre' do
      tuile = carte('COMEDEC').find('.solution-integratrice-card', text: 'Cityviz')

      fenetre = ouvrir(page.find("dialog##{tuile.find('button.solution-integratrice-card__oeil')['aria-controls']}"))

      expect(tuile.text.squish).to include('2/2 données « COMEDEC »')
      expect(fenetre.text(:all).squish).to include('données « COMEDEC » intégrées par cette solution')
    end

    it 'dit « données » dans la tuile, la fenêtre et le tableau d’un logiciel qui les reçoit en direct et par une brique' do
      tuile = carte('COMEDEC').find('.solution-integratrice-card', text: 'Logitud')
      fenetre = ouvrir(page.find("dialog##{tuile.find('button.solution-integratrice-card__oeil')['aria-controls']}"))
      ligne = fenetre.find('li', text: 'Actes de naissance').text(:all).squish
      cellule = page.find('table tbody tr', text: 'Logitud').find_all('td', text: 'Passerelle').first.text(:all).squish

      expect(tuile.text.squish).to include('données « COMEDEC » et via Passerelle')
      expect(ligne).to include('intégrée données « COMEDEC » et via Passerelle')
      expect(cellule).to eq('Intégrée données « COMEDEC » et via Passerelle')
    end

    it 'dit « données » dans les textes de toute la démarche, qui compte des systèmes d’information sources' do
      textes = [page, *page.all('dialog.fr-modal', visible: :all).map { ouvrir(it) }].map { it.text(:all) }.join(' ').squish

      expect(carte('COMEDEC').find('.solution-integratrice-card', text: 'Cityviz').text.squish).to include('2/5 données au total pour ce cas d’usage')
      expect(textes).to include('Sur l’ensemble du cas d’usage : 2/5 données utiles intégrées.')
      expect(textes).to include('Données utiles intégrées par chaque solution : Logiciels métier « clé en main »')
      expect(textes).not_to include('API ou jeux de données au total', 'API et jeux de données utiles intégrés')
    end

    it 'nomme endpoints et systèmes d’information sources sur une carte qui mélange les deux' do
      mixte = carte('Bouquet mixte')

      expect(mixte).to have_text('Par cette solution directement')
      expect(mixte).to have_text('Endpoints et systèmes d’information sources utiles pour ce cas d’usage')
      expect(mixte.text(:all)).to include('Cet endpoint est identifié comme utile', 'Ce système d’information source est identifié comme utile')
    end

    it 'garde les mots d’une carte d’API' do
      entreprise = carte('Bouquet API Entreprise')

      expect(entreprise).to have_text("Par l'API directement")
      expect(entreprise).to have_text("Endpoints de l'API utiles pour ce cas d'usage", normalize_ws: true)
      expect(entreprise).to have_field('Filtrer les endpoints')
      expect(entreprise.find('[data-controller=endpoints]')['data-endpoints-unite-value']).to eq('endpoint')
    end
  end

  describe 'onglets du cas d’usage' do
    let(:demarche) { Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true) }
    let(:page) { Capybara.string(response.body) }
    let(:onglet_solutions) { page.find('#solutions-integratrices', visible: :all) }

    def integratrice(nom, categorie, *apis)
      solution = Solution.create!(nom:, categorie:, slug: nom.parameterize, visible: true)
      apis.each do |api|
        Integration.create!(integratrice: solution, integree: api, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      end
    end

    def recommande(*apis)
      bouquet = Solution.create!(nom: 'Bouquet API Entreprise', categorie: 'brique_logicielle',
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      apis.each { Integration.create!(integratrice: bouquet, integree: it, type_integration: 'expose') }
      Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true, ordre: 1)
      apis.each { Recommandation.create!(demarche:, solution: it, niveau: :niveau_1, visible: true) }
      bouquet
    end

    describe 'avec des solutions ayant intégré des données utiles' do
      before do
        bodacc = Solution.create!(nom: 'API BODACC', categorie: 'api')
        bio = Solution.create!(nom: 'API professionnels BIO', categorie: 'api')
        bouquet = recommande(bodacc, bio)
        Recommandation.create!(demarche:, solution: Solution.create!(nom: 'API Sirene', categorie: 'api'), niveau: :niveau_2, visible: true, ordre: 2)
        integratrice('Acheteza', 'logiciel_metier_cle_en_main', bodacc)
        integratrice('Brique marchés', 'brique_logicielle', bio)
        integratrice('Zeta', 'logiciel_metier_cle_en_main', bodacc, bio)
        sans_donnee = Solution.create!(nom: 'Sans donnée', categorie: 'logiciel_metier_cle_en_main', slug: 'sans-donnee', visible: true)
        cocher_avant_la_regle(demarche, Integration.create!(integratrice: sans_donnee, integree: bouquet, type_integration: 'consomme', statut: '✅ en production'))

        get demarche_path('marches-publics')
      end

      it 'sépare les données disponibles et les solutions en deux onglets comptés' do
        expect(page).to have_css('[role=tab][aria-controls=donnees-disponibles]', text: 'Données disponibles et utiles (2)')
        expect(page).to have_css('[role=tab][aria-controls=solutions-integratrices]:not([disabled])', text: 'Solutions ayant intégré ces données (3)')
        expect(page).to have_css('#donnees-disponibles[role=tabpanel] .reco-card', count: 2)
        expect(page).to have_css('nav.fr-summary a[href="#solutions-integratrices"]', text: 'Solutions ayant intégré ces données')
      end

      it 'range les solutions par catégorie, les plus intégrées d’abord' do
        expect(onglet_solutions.all('h3 > button .section-depliable__titre', visible: :all).map { it.text(:all).squish })
          .to eq(['Logiciels métier « clé en main »', 'Briques logicielles à intégrer'])
        expect(onglet_solutions.all('.solution-integratrice-card__title', visible: :all).map { it.text(:all).squish })
          .to eq(['Zeta', 'Acheteza', 'Brique marchés'])
      end

      it 'titre chaque catégorie d’un bouton fléché qui la déplie, hors accordéon du DSFR, dépliée sans JavaScript' do
        titre = onglet_solutions.first('h3', visible: :all)
        bouton = titre.find('button[aria-expanded=true]', visible: :all)

        expect(titre.all(:xpath, './*', visible: :all).size).to eq(1)
        expect(bouton.first('span', visible: :all)[:class]).to include('fr-icon-arrow-down-s-fill')
        expect(onglet_solutions).to have_css("##{bouton[:'aria-controls']}:not([hidden]) .solution-integratrice-card", visible: :all)
        expect(onglet_solutions).to have_no_css('.fr-accordion, .fr-collapse', visible: :all)
        expect(onglet_solutions[:class]).to include('fr-background-alt--beige-gris-galet')
      end

      it 'badge le titre de chaque catégorie de son nombre de solutions, « Sans développement » hors briques' do
        expect(onglet_solutions.all('h3 > button', visible: :all).map { it.all('.fr-badge', visible: :all).map { it.text(:all).squish } })
          .to eq([['2 logiciels', 'Sans développement'], ['1 brique']])
      end

      it 'présente chaque catégorie d’une phrase, repliée avec elle' do
        phrases = %w[logiciel-metier-cle-en-main brique-logicielle].map do |categorie|
          onglet_solutions.find("#solutions-integratrices-#{categorie} > p:first-child", visible: :all).text(:all).squish
        end

        expect(phrases).to eq([
          "Logiciels métier, sur étagère, conçus pour ce cas d'usage.",
          "Briques techniques logicielles destinées à être intégrées dans un système informatique existant et conçues pour ce cas d'usage."
        ])
      end

      it 'compte sur chaque carte le total du cas d’usage, et son œil ouvre la fenêtre de la solution' do
        carte = onglet_solutions.find('.solution-integratrice-card', text: 'Acheteza', visible: :all)
        fenetre = ouvrir(page.find("dialog.fr-modal##{carte.find('button', text: 'Voir les données intégrées par Acheteza', visible: :all)['aria-controls']}", visible: :all))

        expect(carte.text(:all).squish).to include('1/3 API ou jeux de données au total pour ce cas d’usage')
        expect(carte.text(:all)).not_to include('«')
        expect(fenetre.text(:all).squish).to include('Sur l’ensemble du cas d’usage : 1/3').and include('API BODACC : intégrée')
      end

      it 'propose d’afficher les solutions en cartes, choisies d’office, ou en tableau comparatif' do
        choix = onglet_solutions.find('fieldset', text: 'Affichage des solutions', visible: :all)

        expect(choix).to have_field('Cartes', type: 'radio', checked: true, visible: :all)
        expect(choix).to have_field('Tableau comparatif', type: 'radio', checked: false, visible: :all)
        expect(onglet_solutions.text(:all)).not_to include('Les solutions sont classées')
      end

      it 'compare par catégorie, colonnes groupées par bouquet, les données intégrées par chaque solution' do
        tableaux = onglet_solutions.all('table', visible: :all)
        lignes = tableaux.map do |tableau|
          tableau.all('tbody tr', visible: :all).map { |ligne| ligne.all('th, td', visible: :all).map { it.text(:all).squish } }
        end

        expect(tableaux.map { it.find('caption', visible: :all).text(:all).squish }).to eq([
          'API et jeux de données utiles intégrés par chaque solution : Logiciels métier « clé en main »',
          'API et jeux de données utiles intégrés par chaque solution : Briques logicielles à intégrer'
        ])
        expect(tableaux.first.all('thead th[scope=colgroup]', visible: :all).map { it.text(:all).squish })
          .to eq(['Bouquet API Entreprise', 'Autres API et jeux de données'])
        expect(tableaux.first.all('thead th[scope=col]', visible: :all).map { it.text(:all).squish })
          .to eq(['Solution', 'Données intégrées pour ce cas d’usage', 'API BODACC', 'API professionnels BIO', 'API Sirene'])
        expect(lignes).to eq([
          [['Zeta', '2/3', 'Intégrée', 'Intégrée', 'Non intégrée'], ['Acheteza', '1/3', 'Intégrée', 'Non intégrée', 'Non intégrée']],
          [['Brique marchés', '1/3', 'Non intégrée', 'Intégrée', 'Non intégrée']]
        ])
      end

      it 'annonce chaque case du tableau avec sa solution et sa donnée' do
        tableau = onglet_solutions.first('table', visible: :all)
        case_acheteza_bio = tableau.find('tbody tr', text: 'Acheteza', visible: :all).all('td', visible: :all)[2]
        annonce = case_acheteza_bio['headers'].split.map { tableau.find("##{it}", visible: :all).text(:all).squish }

        expect(annonce + [case_acheteza_bio.text(:all).squish])
          .to eq(['Acheteza', 'Bouquet API Entreprise', 'API professionnels BIO', 'Non intégrée'])
      end

      it 'propose avec le fil d’Ariane les trois tags de l’affichage personnalisé, aucun choisi' do
        entete = page.find('.affichage-personnalise__entete')
        tags = entete.all('button.fr-tag[aria-pressed]')

        expect(entete).to have_css('nav.fr-breadcrumb')
        expect(entete).to have_text('Affichez le contenu de cette page selon les solutions que vous recherchez :')
        expect(tags.map { [it.text.squish, it[:'aria-pressed']] }).to eq([
          ['API et jeux de données', 'false'], ['Logiciels métiers « clé en main »', 'false'], ['Sites de consultation des données', 'false']
        ])
      end

      it 'rouvre les tags sous le fil d’Ariane par le bouton « Affichage personnalisé », caché sans JavaScript' do
        bouton = page.find('.affichage-personnalise__entete button', text: 'Affichage personnalisé', visible: :all)

        expect(bouton[:class]).to include('fr-hidden')
        expect(page.find("##{bouton[:'aria-controls']}.fr-collapse", visible: :all)).to have_css('button.fr-tag', count: 3, visible: :all)
      end

      it 'rattache chaque section des deux onglets à un tag, repliée dans le premier, dépliée dans le second' do
        section = ->(bloc) { [bloc[:'data-filtre'], bloc.find('.section-depliable__titre, h5', visible: :all).text(:all).squish] }
        reco = page.find('#donnees-disponibles .reco-card', text: 'Bouquet API Entreprise')

        expect(reco.all('[data-filtre]', visible: :all).map(&section)).to match([
          ['api', "Par l'API directement"], ['api', start_with('Via une brique logicielle')],
          ['logiciels', start_with('Via un logiciel métier')], ['sites', start_with('Via un site de consultation')]
        ])
        expect(onglet_solutions.all('[data-filtre]', visible: :all).map(&section))
          .to eq([['logiciels', 'Logiciels métier « clé en main »'], ['api', 'Briques logicielles à intégrer']])
        expect(page.all('#donnees-disponibles button.fr-accordion__btn', visible: :all).pluck(:'aria-expanded').uniq).to eq(['false'])
        expect(onglet_solutions.all('h3 > button', visible: :all).pluck(:'aria-expanded').uniq).to eq(['true'])
      end

      it 'propose de trier par données intégrées, choisi d’office, ou par titre, cartes et tableaux ensemble' do
        tri = onglet_solutions.find_field('Trier par :', visible: :all)
        ordre_servi = ->(liste) { liste.all('[data-nom]', visible: :all).map { [it['data-nom'], it['data-ordre']] } }

        expect(tri.all('option', visible: :all).map { [it.text(:all), it.selected?] })
          .to eq([['Le plus de données intégrées', true], ['Titre', false]])
        expect(onglet_solutions.all('[data-tri-solutions-target=liste]', visible: :all).map(&ordre_servi)).to eq([
          [%w[Zeta 0], %w[Acheteza 1]], [%w[Zeta 0], %w[Acheteza 1]], [['Brique marchés', '0']], [['Brique marchés', '0']]
        ])
        expect(onglet_solutions).to have_no_button(text: /Trier par/, visible: :all)
      end

      it 'rend les fenêtres hors des onglets' do
        expect(page).to have_no_css('[role=tabpanel] dialog', visible: :all)
      end
    end

    it 'désactive l’onglet des solutions et le retire du sommaire quand aucune n’a intégré de donnée utile' do
      recommande(Solution.create!(nom: 'API BODACC', categorie: 'api'))

      get demarche_path('marches-publics')

      expect(page).to have_css('[role=tab][aria-controls=solutions-integratrices][disabled]', text: 'Solutions ayant intégré ces données (0)')
      expect(page).to have_no_css('nav.fr-summary a[href="#solutions-integratrices"]')
      expect(page).to have_css('nav.fr-summary a[href="#donnees-disponibles"]', text: 'Données disponibles et utiles')
    end

    describe 'encadré en fin d’onglet Données disponibles' do
      let(:bodacc) { Solution.create!(nom: 'API BODACC', categorie: 'api') }
      let(:bio) { Solution.create!(nom: 'API professionnels BIO', categorie: 'api') }
      let(:encadre) { page.find('#donnees-disponibles .fiche-page > :last-child') }

      def lien(texte) = encadre.find_link(texte, href: '#solutions-integratrices')
      def zone_matomo(element) = element.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone']

      it 'mène au tableau comparatif sur ordinateur et aux cartes sur téléphone quand le tableau est utile' do
        recommande(bodacc, bio)
        integratrice('Acheteza', 'logiciel_metier_cle_en_main', bodacc)
        integratrice('Zeta', 'logiciel_metier_cle_en_main', bodacc, bio)
        integratrice('Brique marchés', 'brique_logicielle', bio)

        get demarche_path('marches-publics')

        expect(encadre).to have_text('Tableau comparatif des 3 solutions')
        expect(lien('Consulter le tableau comparatif')[:class].split).to include('fr-hidden', 'fr-unhidden-md')
        expect(lien('Voir les 3 solutions')[:class].split).to include('fr-hidden-md')
        expect([zone_matomo(lien('Voir les 3 solutions'))] + encadre.all('a').map { [it['data-matomo-action'], it['data-matomo-nom']] })
          .to eq(["Cas d'usage › Fin des données disponibles",
                  ['Afficher les solutions', 'Tableau comparatif'], ['Afficher les solutions', 'Cartes']])
      end

      it 'mène aux cartes sur tous les écrans avec une seule donnée, le tableau n’ayant qu’une colonne' do
        recommande(bodacc)
        integratrice('Acheteza', 'logiciel_metier_cle_en_main', bodacc)
        integratrice('Zeta', 'logiciel_metier_cle_en_main', bodacc)

        get demarche_path('marches-publics')

        expect(encadre.all('a').map { [it.text, it[:class].split.grep(/hidden/)] }).to eq([['Voir les 2 solutions', []]])
      end

      it 'dit « Voir la solution » quand une seule solution a intégré les données' do
        recommande(bodacc, bio)
        integratrice('Acheteza', 'logiciel_metier_cle_en_main', bodacc, bio)

        get demarche_path('marches-publics')

        expect(encadre.all('a').map { [it.text, it[:class].split.grep(/hidden/)] }).to eq([['Voir la solution', []]])
      end

      it 'n’apparaît pas quand aucune solution n’a intégré les données' do
        recommande(bodacc)

        get demarche_path('marches-publics')

        expect(page).to have_no_css(%([data-matomo-zone="Cas d'usage › Fin des données disponibles"]))
      end
    end

    describe 'fenêtre des données intégrées' do
      let(:bodacc) { Solution.create!(nom: 'API BODACC', categorie: 'api') }
      let(:bio) { Solution.create!(nom: 'API professionnels BIO', categorie: 'api') }

      def zone_matomo(element) = element.find(:xpath, 'ancestor::*[@data-matomo-zone][1]')['data-matomo-zone']

      def lien_de_comparaison(modale)
        lien = modale.find_link('Comparer avec les autres solutions', href: '#solutions-integratrices', visible: :all)
        [modale.find('h2', visible: :all).text(:all).squish, zone_matomo(lien), lien['data-matomo-action'], lien['data-matomo-nom']]
      end

      it 'propose de comparer avec les autres solutions quand le tableau est utile' do
        recommande(bodacc, bio)
        integratrice('Acheteza', 'logiciel_metier_cle_en_main', bodacc)
        integratrice('Zeta', 'logiciel_metier_cle_en_main', bodacc, bio)

        get demarche_path('marches-publics')

        zone = "Cas d'usage › Modale données intégrées"
        expect(page.all('dialog', visible: :all).map { lien_de_comparaison(ouvrir(it)) }.uniq)
          .to contain_exactly(['Acheteza', zone, 'Comparer avec les autres solutions', 'Acheteza'],
            ['Zeta', zone, 'Comparer avec les autres solutions', 'Zeta'])
      end

      it 'ne propose pas de comparer quand une seule solution a intégré les données' do
        recommande(bodacc, bio)
        integratrice('Acheteza', 'logiciel_metier_cle_en_main', bodacc, bio)

        get demarche_path('marches-publics')

        expect(page).to have_css('dialog', visible: :all)
        expect(page.all('dialog', visible: :all).map { ouvrir(it) }).to all(have_no_link('Comparer avec les autres solutions', visible: :all))
      end
    end
  end

  describe 'accès direct à la donnée recommandée' do
    it 'renvoie vers la page d’une API qui a la sienne, et compte les logiciels qui l’utilisent' do
      demarche = Demarche.create!(nom: 'Facturation', slug: 'facturation', visible: true)
      sfip = Solution.create!(nom: 'API SFIP', categorie: 'api', a_une_fiche: true, slug: 'api-sfip', visible: true,
        organisations: [Organisation.create!(nom: 'DGFiP', public_ou_prive: 'Public')])
      Recommandation.create!(demarche:, solution: sfip, niveau: :niveau_2, visible: true)
      logiciel = Solution.create!(nom: 'Astre GF', slug: 'astre-gf', categorie: 'logiciel_metier_cle_en_main', visible: true)
      Integration.create!(integratrice: logiciel, integree: sfip, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])

      get demarche_path('facturation')

      expect(Capybara.string(response.body)).to have_link("Plus d'informations sur API SFIP", href: '/solutions/api-sfip')
      carte = Capybara.string(response.body).find('#donnees-disponibles .solution-integratrice-card', text: 'Astre GF')
      expect(carte).to have_css('.indicator--green.fr-icon-check-line')
    end

    it 'ne renvoie pas vers une fiche retirée du site' do
      demarche = Demarche.create!(nom: 'Démarches proactives', slug: 'demarches-proactives', visible: true)
      retiree = Solution.create!(nom: 'Bouquet retiré', categorie: 'brique_logicielle', slug: 'bouquet-retire', visible: false,
        organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
      Recommandation.create!(demarche:, solution: retiree, niveau: :niveau_2, visible: true)

      get demarche_path('demarches-proactives')

      expect(response.body).not_to include('Plus d&#39;informations sur')
    end

    it 'montre la carte data.gouv du jeu de données même sans lien de demande d’accès ni endpoint utile' do
      demarche = Demarche.create!(nom: 'Démarches proactives', slug: 'demarches-proactives', visible: true)
      extrait = Solution.create!(nom: 'Extrait des coordonnées des étudiants boursiers', categorie: 'base_de_donnees',
        uid_datagouv: 'extrait1')
      Recommandation.create!(demarche:, solution: extrait, niveau: :niveau_2, visible: true)

      get demarche_path('demarches-proactives')

      expect(response.body).to include('Par le jeu de données directement')
      expect(response.body).to include('https://www.data.gouv.fr/fr/datasets/extrait1')
      expect(response.body).to include('Voir le jeu de données sur Data.gouv.fr')
      expect(response.body.scan('Aucune solution référencée').size).to eq(3)
    end

    it 'grise l’accordéon quand la donnée n’est pas sur data.gouv' do
      demarche = Demarche.create!(nom: 'Démarches proactives', slug: 'demarches-proactives', visible: true)
      a_venir = Solution.create!(nom: 'Nombre d’étudiants boursiers par territoire', categorie: 'base_de_donnees')
      Recommandation.create!(demarche:, solution: a_venir, niveau: :niveau_2, visible: true)

      get demarche_path('demarches-proactives')

      expect(response.body.scan('Aucune solution référencée').size).to eq(4)
    end
  end

  describe 'ordre des recommandations' do
    it 'suit l’ordre importé de Grist, pas celui des ids' do
      demarche = Demarche.create!(nom: 'Marchés publics', slug: 'marches-publics', visible: true)
      bio = Solution.create!(nom: 'API professionnels BIO', categorie: 'api')
      bodacc = Solution.create!(nom: 'API BODACC', categorie: 'api')
      Recommandation.create!(demarche:, solution: bio, niveau: :niveau_2, visible: true, ordre: 2)
      Recommandation.create!(demarche:, solution: bodacc, niveau: :niveau_2, visible: true, ordre: 1)

      get demarche_path('marches-publics')

      expect(response.parsed_body.css('.reco-card h3').map { it.text.squish })
        .to contain_exactly(include('Via « API BODACC'), include('Via « API professionnels BIO'))
      expect(response.parsed_body.css('.reco-card h3').first.text).to include('API BODACC')
    end
  end

  describe 'libellés des moyens d’accès' do
    it 'nomme chaque accordéon par catégorie, avec son compte ou son absence' do
      demarche = Demarche.create!(nom: 'Cantine', slug: 'cantine', visible: true)
      api_qf = Solution.create!(nom: 'API Quotient familial', categorie: 'api')
      Recommandation.create!(demarche:, solution: api_qf, niveau: :niveau_2, visible: true)
      [%w[Alpha brique_logicielle], %w[Beta brique_logicielle], %w[Acheteza logiciel_metier_cle_en_main]].each do |nom, categorie|
        integratrice = Solution.create!(nom:, slug: nom.downcase, categorie:, visible: true)
        Integration.create!(integratrice:, integree: api_qf, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])
      end

      get demarche_path('cantine')

      expect(response.parsed_body.css('#donnees-disponibles .fr-accordion__title').map { it.text.squish }.drop(1)).to eq([
        'Via une brique logicielle à intégrer 2 briques',
        'Via un logiciel métier « clé en main » 1 logiciel Sans développement',
        'Via un site de consultation Aucun site (Aucune solution référencée)'
      ])
    end
  end

  describe 'anciennes URLs /cas-d-usages' do
    it 'redirige la liste en 301 vers /demarches en conservant les filtres' do
      get '/cas-d-usages?target-users=particuliers'

      expect(response).to redirect_to('/demarches?target-users=particuliers')
      expect(response).to have_http_status(:moved_permanently)
    end

    it 'redirige en 301 vers /demarches/:slug' do
      get '/cas-d-usages/tarification-cantine-scolaire-a-1eur'

      expect(response).to redirect_to('/demarches/tarification-cantine-scolaire-a-1eur')
      expect(response).to have_http_status(:moved_permanently)
    end

    it 'redirige l’ancien slug publié de suivi-des-tiers-aides vers le nouveau' do
      get '/cas-d-usages/aides-publiques-personnes-morales-et-entreprises-individuelles-suivi-des-tiers-aides'

      expect(response).to redirect_to('/demarches/aides-publiques-entreprises-et-associations-suivi-des-tiers-aides')
      expect(response).to have_http_status(:moved_permanently)
    end
  end

  describe 'cas d’usage qui recommande de transmettre des données' do
    let(:page) { Capybara.string(response.body) }

    def carte(recommandee) = page.find('.reco-card', text: /Via «\s+#{Regexp.escape(recommandee)}\s+»/)
    def en_production(integratrice, integree, demarche) = Integration.create!(integratrice:, integree:, type_integration: 'consomme', statut: '✅ en production', demarches: [demarche])

    describe 'API en écriture recommandée à côté des données à récupérer' do
      before do
        demarche = Demarche.create!(nom: 'Inscription d’un étudiant', slug: 'inscription-etudiant', visible: true)
        bouquet = Solution.create!(nom: 'Bouquet API Particulier', categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: 'DINUM', public_ou_prive: 'Public')])
        lues = [Solution.create!(nom: 'API Statut étudiant', categorie: 'api'), Solution.create!(nom: 'API Statut boursier', categorie: 'api')]
        Recommandation.create!(demarche:, solution: bouquet, niveau: :niveau_2, visible: true)
        lues.each do |api|
          Integration.create!(integratrice: bouquet, integree: api, type_integration: 'expose')
          Recommandation.create!(demarche:, solution: api, niveau: :niveau_1, visible: true)
        end
        ecriture = Solution.create!(nom: 'API Statut étudiant - écriture', categorie: 'api')
        Recommandation.create!(demarche:, solution: ecriture, niveau: :niveau_2, sens: :transmettre, visible: true,
          donnees_utiles: 'Inscription de l’étudiant')
        ganesh = Solution.create!(nom: 'Ganesh', slug: 'ganesh', categorie: 'logiciel_metier_cle_en_main', visible: true)
        [*lues, ecriture].each { en_production(ganesh, it, demarche) }
        en_production(Solution.create!(nom: 'Pégase', slug: 'pegase', categorie: 'logiciel_metier_cle_en_main', visible: true), lues.first, demarche)
        en_production(Solution.create!(nom: 'Apogée', slug: 'apogee', categorie: 'logiciel_metier_cle_en_main', visible: true), ecriture, demarche)

        get demarche_path('inscription-etudiant')
      end

      it 'ne compte pas l’API en écriture dans le score des logiciels' do
        expect(carte('Bouquet API Particulier').find('.solution-integratrice-card', text: 'Ganesh').text.squish)
          .to include('2/2 API ou jeux de données au total pour ce cas d’usage')
        expect(page.find('#solutions-integratrices').text(:all)).not_to include('API Statut étudiant - écriture')
        expect(page.find('#solutions-integratrices')).to have_no_text('Apogée')
      end

      it 'présente l’API en écriture dans un onglet à part, signalé à la fin des données disponibles' do
        expect(page).to have_button('Données disponibles et utiles (1)')
        expect(page).to have_button('Données à partager (1)')
        expect(page.find('#donnees-disponibles')).to have_link('Voir les données à partager', href: '#donnees-a-transmettre')
        expect(page.find('#donnees-disponibles')).to have_no_text('API Statut étudiant - écriture')
        section = page.find('#donnees-a-transmettre')
        expect(section).to have_text('Pour simplifier cette démarche, il est utile de partager')
        ecriture = section.find('.reco-card', text: /Via «\s+API Statut étudiant - écriture\s+»/)

        expect(ecriture).to have_text('Données à partager :')
        expect(ecriture).to have_text('Moyens de partager ces données :')
        expect(ecriture).to have_no_text('Informations à saisir pour récupérer la donnée')
        expect(ecriture.text(:all)).to include('Apogée')
        expect(ecriture).to have_no_css('.integration-indicator')
        expect(section).to have_no_text('Bouquet API Particulier')
      end

      it 'ne montre ni compteur ni comparaison sur la fiche d’un logiciel qui n’intègre que l’API en écriture' do
        get solution_path('apogee')

        cas_usage = page.find('.demarche-card', text: 'Inscription d’un étudiant')
        expect(cas_usage).to have_no_css('.integration-indicator')
        expect(cas_usage).to have_no_link('Comparer avec les autres solutions')
      end
    end
  end
end
