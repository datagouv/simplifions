require_relative '../harness'

DOSSIER = 'catalogue-ordre'.freeze

def lu(&) = ActiveRecord::Base.uncached(&)

def cartes(page, selecteur) = page.all(selecteur).map { it.text.squish }

def ranger_en_brouillon(page, fiche, rang)
  avant = lu { fiche.reload.ordre }
  Verify.modifier_la_fiche(page, 'Rang' => rang)
  page.assert_text(/« #{Regexp.escape(fiche.nom)}[^»]*» : brouillon enregistré, non publié\./)
  raise "base changée avant publication : #{avant.inspect} -> #{lu { fiche.reload.ordre }.inspect}" unless lu { fiche.reload.ordre } == avant

  page.click_button 'Publier le brouillon'
end

def rang_dans_l_admin(page, demarche)
  Verify.ouvrir_fiche(page, demarche.nom)
  ranger_en_brouillon(page, demarche, '1')
  page.assert_text "« #{demarche.nom} » enregistré."
  raise "base après publication : #{lu { demarche.reload.ordre }.inspect}" unless lu { demarche.reload.ordre } == 1

  Verify.evidence(DOSSIER, page, 'rang-admin', "#{demarche.nom} ordre=#{demarche.ordre}")
end

def selection_de_l_equipe(page, demarche)
  page.visit('/demarches')
  page.assert_selector :select, 'Trier par :', selected: 'Pertinence'
  premiere = cartes(page, '.demarche-card h3').first
  en_base = lu { Demarche.catalogue({}).first.nom }
  raise "première carte #{premiere}, en base #{en_base}" unless premiere == demarche.nom && en_base == demarche.nom

  Verify.evidence(DOSSIER, page, 'selection', "premiere_carte=#{premiere} premiere_en_base=#{en_base}")
end

def recherche(page, mots, attendu)
  page.visit('/demarches')
  Verify.rechercher(page, mots)
  trouvees = cartes(page, '.demarche-card h3')
  en_base = lu { Demarche.catalogue('q' => mots).map(&:nom) }
  raise "recherche #{trouvees}, en base #{en_base}" unless trouvees == attendu && en_base == attendu

  Verify.evidence(DOSSIER, page, 'recherche', "cartes=#{trouvees} base=#{en_base}")
end

def alphabetique(page, mots, attendu)
  page.select 'Ordre alphabétique', from: 'Trier par :'
  page.click_button 'Trier'
  page.assert_current_path(/sort=nom/, url: false)
  triees = cartes(page, '.demarche-card h3')
  en_base = lu { Demarche.catalogue('q' => mots, 'sort' => 'nom').map(&:nom) }
  raise "alphabétique #{triees}, en base #{en_base}" unless triees == attendu && en_base == attendu

  Verify.evidence(DOSSIER, page, 'alphabetique', "url=#{page.current_url[/\?.*/]} cartes=#{triees} base=#{en_base}")
end

def solutions_dans_l_ordre(page, mots, classee, sans_rang)
  page.visit('/admin')
  Verify.ouvrir_solution(page, classee.nom)
  ranger_en_brouillon(page, classee, '1')
  page.assert_text(/« #{Regexp.escape(classee.nom)}[^»]*» enregistré\./)
  page.visit('/solutions')
  premiere = cartes(page, '.fr-card__title').first
  raise "première solution #{premiere}" unless premiere == classee.nom

  page.visit("/solutions?#{{ q: mots, sort: 'nom' }.to_query}")
  par_nom = cartes(page, '.fr-card__title')
  raise "solutions par nom #{par_nom}" unless par_nom == [sans_rang.nom, classee.nom]

  Verify.evidence(DOSSIER, page, 'solutions', "premiere=#{premiere} ordre=#{lu { classee.reload.ordre }} par_nom=#{par_nom}")
end

def rang_refuse(page, demarche)
  page.visit('/admin')
  Verify.ouvrir_fiche(page, demarche.nom)
  ranger_en_brouillon(page, demarche, '0')
  groupe = page.find_field('Rang').find(:xpath, 'ancestor::div[contains(@class, "fr-input-group")][1]')
  erreur = groupe.find('.fr-message--error').text
  raise "erreur sous Rang : #{erreur}" unless groupe[:class].include?('fr-input-group--error') && erreur.include?('supérieur à 0')
  raise "base #{lu { demarche.reload.ordre }.inspect}" unless lu { demarche.reload.ordre } == 1

  Verify.evidence(DOSSIER, page, 'rang-refuse', "erreur=#{erreur} ordre=#{demarche.ordre}")
end

Verify.drive(__FILE__) do |page|
  mots = "Vérif ordre #{Verify.browser}"
  fiches = { Demarche => {}, Solution => { categorie: 'logiciel_metier_cle_en_main' } }.to_h do |modele, attributs|
    [modele, %w[Zèbre abeille].map { modele.create!(nom: "Vérif ordre #{it} #{Verify.browser}", slug: "verif-ordre-#{it.parameterize}-#{Verify.browser}", visible: true, **attributs) }]
  end
  zebre, abeille = fiches[Demarche]
  Verify.login(page)

  Verify.check('Rank in the admin') { rang_dans_l_admin(page, zebre) }
  Verify.check('Team order') { selection_de_l_equipe(page, zebre) }
  Verify.check('Search keeps it') { recherche(page, mots, [zebre.nom, abeille.nom]) }
  Verify.check('Alphabetical') { alphabetique(page, mots, [abeille.nom, zebre.nom]) }
  Verify.check('Solutions') { solutions_dans_l_ordre(page, mots, *fiches[Solution]) }
  Verify.check('Refused rank') { rang_refuse(page, zebre) }
ensure
  fiches&.values&.flatten&.each(&:destroy)
end
