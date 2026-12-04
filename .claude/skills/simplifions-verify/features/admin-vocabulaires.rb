require_relative '../harness'

DOSSIER = 'admin-vocabulaires'.freeze

def ajouter(page, nom, slug)
  page.click_link 'Ajouter un usager'
  raise "catégorie préremplie : #{page.find_field('Catégorie').value}" unless page.find_field('Catégorie').value == 'usager'

  page.fill_in 'Nom', with: nom
  page.fill_in 'Slug', with: slug
  page.click_button 'Enregistrer'
  page.assert_text "« #{nom} » enregistré."
  Vocabulaire.find_by!(nom:).tap do |ligne|
    page.assert_current_path("/admin/vocabulaires/#{ligne.id}")
    page.assert_selector 'h1', text: nom
  end
end

def lecture_et_fil(page, nom, slug)
  lecture = page.all('dt').map { |terme| "#{terme.text}=#{terme.find(:xpath, 'following-sibling::dd[1]').text}" }
  raise "lecture #{lecture}" unless lecture.first(2) == ["Slug=#{slug}", 'Catégorie=Usager']

  fil = page.all('.fr-breadcrumb__list li', visible: :all).map { |etape| etape.text(:all).strip }
  raise "fil #{fil}" unless fil == ['Administration', 'Vocabulaires', nom]

  "lecture=#{lecture.join(' | ')} fil=#{fil.join(' > ')}"
end

def renommer(page, ancien, nouveau)
  page.click_link 'Modifier'
  page.fill_in 'Nom', with: nouveau
  page.click_button 'Enregistrer'
  page.assert_text "« #{nouveau} » enregistré."
  page.assert_selector 'h1', text: nouveau unless nouveau == ancien
end

def usagers_en_base = ActiveRecord::Base.uncached { Vocabulaire.categorie_usager.ranges.pluck(:nom) }

def usagers_affiches(page) = page.all('#lignes-usager tr td:first-child a').map(&:text)

def ranger_au_clavier(page, nom)
  avant = usagers_en_base
  page.visit('/admin/vocabulaires')
  page.find_link("Modifier #{nom}").send_keys(:enter)
  page.fill_in 'Position', with: avant.size - 1
  page.click_button 'Enregistrer'
  page.assert_text "« #{nom} » enregistré."
  attendu = avant.dup.tap { it[-2], it[-1] = it[-1], it[-2] }
  raise "base=#{usagers_en_base}" unless usagers_en_base == attendu

  page.visit('/admin/vocabulaires')
  raise "liste=#{usagers_affiches(page)}" unless usagers_affiches(page) == attendu
  raise 'flèches encore présentes' if page.has_css?('button[name=sens]', wait: 0)

  Verify.evidence(DOSSIER, page, 'range-clavier', "ordre=#{usagers_en_base}")
end

def ranger_en_glissant(page, nom)
  page.visit('/admin/vocabulaires')
  methode = Verify.glisser(page, '#message-vocabulaires .fr-valid-text', "« #{nom} » déplacé en position 1.") do
    page.visit('/admin/vocabulaires')
    [page.find('#lignes-usager tr', text: nom).find('[data-poignee]'), page.first('#lignes-usager tr').find('[data-poignee]')]
  end
  raise "base=#{usagers_en_base}" unless usagers_en_base.first == nom

  page.visit('/')
  public = page.all('select[name="target-users"] option').map(&:text).compact_blank
  raise "filtre public #{public}" unless public.index(nom) < public.index(usagers_en_base.second)

  page.visit('/admin/vocabulaires')
  categorie_fixe = page.all('section:has(#categorie-solution) [data-poignee]').size
  raise "catégorie de solution rangeable (#{categorie_fixe})" unless categorie_fixe.zero?

  Verify.evidence(DOSSIER, page, 'range-glisser', "methode=#{methode} ordre=#{usagers_en_base} filtre_accueil=#{public}")
end

def supprimer(page, nom)
  Verify.rubrique(page, 'Vocabulaires')
  page.assert_no_selector :button, 'Supprimer'
  Verify.ouvrir_depuis_la_liste(page, nom)
  page.click_link 'Modifier'
  page.accept_confirm("Supprimer « #{nom} » ?") { page.click_button 'Supprimer' }
  page.assert_text "« #{nom} » supprimé."
  page.assert_no_selector 'td', text: nom
end

def categorie_gardee(page)
  api = Vocabulaire.find_by!(nature: 'api')
  page.visit("/admin/vocabulaires/#{api.id}/edit")
  page.accept_confirm(/\ASupprimer « #{api.nom} » \?/) { page.click_button 'Supprimer' }
  message = page.find('.fr-alert--error').text.squish
  reste = ActiveRecord::Base.uncached { Vocabulaire.exists?(api.id) }
  raise "message=#{message} reste=#{reste}" unless message.include?('est une catégorie de solution') && reste

  Verify.evidence(DOSSIER, page, 'categorie-gardee', "mot=#{api.nom} message=#{message} reste_en_base=#{reste}")
  page.accept_confirm { page.find('.fr-breadcrumb').click_link('Vocabulaires') }
  page.assert_current_path('/admin/vocabulaires')
end

def type_api_garde(page)
  type_api = Vocabulaire.categorie_type_solution.find_by!(slug: 'api')
  page.visit("/admin/vocabulaires/#{type_api.id}/edit")
  page.accept_confirm(/\ASupprimer « #{type_api.nom} » \?/) { page.click_button 'Supprimer' }
  suppression = page.find('.fr-alert--error').text.squish
  page.fill_in 'Slug', with: 'api-verif'
  page.click_button 'Enregistrer'
  page.assert_text 'reste « api »'
  slug = ActiveRecord::Base.uncached { type_api.reload.slug }
  raise "suppression=#{suppression} slug=#{slug}" unless suppression.include?('repère les solutions de type API') && slug == 'api'

  Verify.evidence(DOSSIER, page, 'type-api-garde', "suppression=#{suppression} slug_en_base=#{slug}")
  page.accept_confirm { page.find('.fr-breadcrumb').click_link('Vocabulaires') }
  page.assert_current_path('/admin/vocabulaires')
end

def prouver_la_suppression(page, nom)
  reste = ActiveRecord::Base.uncached { Vocabulaire.where(nom:).count }
  raise "#{reste} ligne(s) restée(s) en base" unless reste.zero?

  Verify.evidence(DOSSIER, page, 'supprime', "reste_en_base=#{reste}")
  Verify.logout(page)
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  slug = "verif-verify-map-#{Verify.browser}"

  Verify.check('Reach the table') do
    Verify.login(page)
    Verify.rubrique(page, 'Vocabulaires')
    page.assert_selector 'h1', text: 'Vocabulaires'
  end

  ligne = Verify.check('Add') do
    ajouter(page, nom, slug).tap do |cree|
      Verify.evidence(DOSSIER, page, 'cree',
        "id=#{cree.id} nom=#{cree.nom} categorie=#{cree.categorie} url=#{page.current_path} #{lecture_et_fil(page, nom, slug)} onglet=#{page.title}")
    end
  end

  Verify.check('Read back') { raise "catégorie #{ligne.categorie}" unless ligne.categorie == 'usager' }

  Verify.check('Rename') do
    renommer(page, nom, "#{nom} modifié")
    Verify.evidence(DOSSIER, page, 'modifie', "url=#{page.current_path} nom_en_base=#{ActiveRecord::Base.uncached { ligne.reload.nom }} onglet=#{page.title}")
    renommer(page, "#{nom} modifié", nom)
  end

  Verify.check('Rank') do
    ranger_au_clavier(page, nom)
    ranger_en_glissant(page, nom)
  end

  Verify.check('Delete') { supprimer(page, nom) }

  Verify.check('Category kept') { categorie_gardee(page) }

  Verify.check('API type kept') { type_api_garde(page) }

  Verify.check('Proof') { prouver_la_suppression(page, nom) }
ensure
  Vocabulaire.where(nom: [nom, "#{nom} modifié"]).destroy_all
end
