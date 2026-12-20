require_relative '../harness'

DOSSIER = 'admin-recommandations-en-ligne'.freeze

def carte_a_completer(demarche)
  fiche = demarche.recommandations.sur_la_fiche
  cartes = fiche.select(&:niveau_2?)
  donnees = Demarche.rattachement(cartes, fiche.select(&:niveau_1?), &:solution_id)
  cochees = Demarche.find(demarche.id).appliquer_brouillon.integration_ids
  integrations = Demarche.rattachement(cartes, demarche.integrations_proposees.to_a, &:integree_id)
  cartes.find do |carte|
    !carte.retiree? && donnees[carte].present? && (carte.solution.exposee_ids - fiche.map(&:solution_id)).any? &&
      integrations.fetch(carte, []).any? { !it.id.in?(cochees) }
  end
end

def contexte
  demarches = Demarche.visibles.where.not(slug: [nil, '']).sort_by { -it.recommandations.niveau_2.count }
  demarche, carte = demarches.lazy.filter_map { |ligne| [ligne, carte_a_completer(ligne)] if carte_a_completer(ligne) }.first
  solution = Solution.where(categorie: 'api').where.not(id: demarche.recommandations.select(:solution_id)).reject(&:privee?).first
  { demarche:, solution:, a_completer: carte, brouillon: demarche.brouillon,
    avant: demarche.recommandations.to_h { [it.id, it.attributes.slice('ordre', 'description', 'brouillon')] } }
end

def lu(&) = ActiveRecord::Base.uncached(&)
def fiche(ctx) = lu { ctx[:demarche].recommandations.sur_la_fiche }
def cartes_publiques(page, demarche) = page.visit("/demarches/#{demarche.slug}").then { page.all('.reco-card').map(&:text) }
def titre(page, id) = page.find("##{id}").text.squish

def cartes(page, ctx)
  page.visit("/admin/demarches/#{ctx[:demarche].id}/edit")
  Verify.deplier_les_cartes(page)
  attendu = fiche(ctx).partition(&:niveau_2?).map(&:size)
  lu_ = [titre(page, 'onglet-recommandations'), page.all('.donnees-disponibles li').size]
  raise "titre et données utiles #{lu_} pour #{attendu}" unless lu_ == ["Solutions recommandées (#{attendu.first})", attendu.last]

  ctx[:carte] = fiche(ctx).find(&:niveau_2?)
  Verify.evidence(DOSSIER, page, 'cartes', "titres=#{lu_} premiere=#{Verify.cartes_de_la_fiche(page).first.first('p').text}")
end

def modifier(page, ctx)
  carte = ctx[:carte]
  Verify.modifier_la_carte(page, carte.solution, 'Données utiles disponibles' => 'Vérif modifiée')
  raise 'carte repliée par l’enregistrement' if page.has_css?('.cartes-recommandees [data-section-depliable-target=bouton][aria-expanded=false]', wait: 0)

  focus = page.evaluate_script('document.activeElement.parentElement.id')
  base = lu { carte.reload.slice(:donnees_utiles, :brouillon) }
  raise "focus #{focus}" unless focus == "message-contenu_recommandation_#{carte.id}"
  raise 'Enregistrer actif sans modification' unless page.find("#recommandation_#{carte.id} [data-enregistrer-sur-place]").disabled?

  raise "base #{base}" unless base['donnees_utiles'] == carte.donnees_utiles && base['brouillon']&.dig('donnees_utiles') == 'Vérif modifiée'

  Verify.modifier_la_carte(page, carte.solution, 'Données utiles disponibles' => carte.donnees_utiles.to_s)
  Verify.evidence(DOSSIER, page, 'modifiee', "message=#{page.find("#message-contenu_recommandation_#{carte.id}").text} focus=#{focus} en_base=#{base['donnees_utiles'].inspect} brouillon=#{base['brouillon']['donnees_utiles']}")
end

def libelles_proposables = Solution.where(categorie: %w[api base_de_donnees]).or(Solution.where(id: Vocabulaire.categorie_type_solution.find_by!(slug: 'api').solution_ids)).map { it.libelle_admin.squish }
def options(page) = page.evaluate_script('[...document.getElementById("modele-recommandables").content.querySelectorAll("[data-choix-filtrable-nom]")].map((choix) => choix.dataset.choixFiltrableNom)')

def choix(page, ctx)
  Verify.deplier_les_cartes(page)
  carte = page.find("#recommandation_#{ctx[:carte].id}")
  carte.click_button "Changer la solution #{ctx[:carte].solution.libelle_admin}"
  choisie = carte.find_field('Rechercher une solution').value
  focus = page.evaluate_script('document.activeElement.id')
  raise "solution choisie #{choisie}, focus #{focus}" unless choisie == ctx[:carte].solution.libelle_admin.squish && focus.end_with?('filtre')

  Verify.filtrer(carte, 'zzz')
  raise 'filtre sans effet' unless Verify.cases_affichees(carte).empty?

  carte.click_button 'Annuler'
  raise 'titre non revenu' unless carte.has_css?('h3', text: ctx[:carte].solution.libelle_admin) && carte.has_no_field?('Rechercher une solution')

  proposees = options(page)
  attendues, hors_filtre = lu { [libelles_proposables, Solution.count - libelles_proposables.size] }
  raise "options en trop #{proposees - attendues}, manquantes #{attendues - proposees}" unless proposees.sort == attendues.sort && proposees.size == attendues.size
  raise 'aucune solution hors filtre en base : le filtre n’est pas éprouvé' unless hors_filtre.positive?

  Verify.evidence(DOSSIER, page, 'choix', "proposees=#{proposees.size} hors_filtre_en_base=#{hors_filtre} choisie_a_la_modification=#{choisie}")
  Verify.fenetre(page, 'Ajouter une solution recommandée')
end

def erreur(page)
  page.find('dialog[open]').click_button 'Enregistrer'
  erreur = page.find('dialog[open] .fr-message--error', text: 'Choisissez une solution')
  Verify.evidence(DOSSIER, page, 'erreur', "fenetre=#{page.find('dialog[open] .fr-modal__title').text} erreur=#{erreur.text}")
end

def ajouter(page, ctx)
  dialog = page.find('dialog[open]')
  Verify.choisir(dialog, 'Solution (obligatoire)', ctx[:solution].libelle_admin.squish)
  dialog.click_button 'Enregistrer'
  page.assert_selector '#message-recommandations .fr-valid-text', text: ctx[:solution].libelle_admin
  ctx[:ajoutee] = lu { ctx[:demarche].recommandations.find_by!(solution: ctx[:solution]) }
  page.find("#recommandation_#{ctx[:ajoutee].id}").assert_text(/Ajoutée au brouillon/i)
  compte = titre(page, 'onglet-recommandations')
  Verify.evidence(DOSSIER, page, 'ajoutee', "titre=#{compte} visible=#{ctx[:ajoutee].visible} brouillon=#{ctx[:ajoutee].brouillon.slice('visible')}")
end

def contenu(page, ctx)
  premiere, seconde = fiche(ctx).select { it.niveau_2? && !it.retiree? }.first(2)
  page.visit("/admin/demarches/#{ctx[:demarche].id}/edit")
  Verify.deplier_les_cartes(page)
  champ = ->(carte) { page.find("#recommandation_#{carte.id} textarea[name='recommandation[donnees_utiles]']") }
  champ.(seconde).set('Vérif contenu non enregistré')
  champ.(premiere).set('Vérif contenu enregistré')
  page.find("#recommandation_#{premiere.id}").click_button "Enregistrer le contenu de #{premiere.solution.libelle_admin}"
  page.assert_selector "#message-contenu_recommandation_#{premiere.id} .fr-valid-text", text: premiere.solution.libelle_admin
  raise 'Enregistrer de l’autre carte grisé malgré sa saisie' if page.find("#recommandation_#{seconde.id} [data-enregistrer-sur-place]").disabled?
  base = lu { premiere.reload.appliquer_brouillon.donnees_utiles }
  garde = champ.(seconde).value
  raise "contenu : base #{base.inspect}, saisie de l’autre carte #{garde.inspect}" unless base == 'Vérif contenu enregistré' && garde == 'Vérif contenu non enregistré'

  question = page.dismiss_confirm { page.click_link 'Solutions', match: :first }
  raise "départ sans question : #{question.inspect}" unless question == 'Quitter sans enregistrer les modifications ?'

  champ.(seconde).set(seconde.donnees_utiles.to_s)
  sens = basculer_le_sens(page, seconde)
  parametres = parametres_masques(page, seconde)
  Verify.evidence(DOSSIER, page, 'contenu', "base=#{base} autre_carte_gardee=#{garde} question=#{question} sens=#{sens} parametres=#{parametres}")
end

def basculer_le_sens(page, carte)
  zone = page.find("#recommandation_#{carte.id}")
  libelle = -> { zone.find("label[for='#{zone.find("textarea[name='recommandation[donnees_utiles]']")[:id]}']").text }
  initial = carte.transmettre? ? 'Partager des données' : 'Récupérer des données'
  autre = carte.transmettre? ? 'Récupérer des données' : 'Partager des données'
  zone.choose(autre, allow_label_click: true)
  apres = [libelle.().lines.first.strip, zone.has_text?('En mode « Partager des données », la recommandation est affichée', wait: 0)]
  avertie = zone.has_text?('Videz ce champ avant d’enregistrer', wait: 1)
  raise "avertissement « Videz ce champ » : #{avertie}" unless avertie == (!carte.transmettre? && carte.parametres_a_saisir.present?)
  zone.choose(initial, allow_label_click: true)
  raise "sens basculé : #{apres}" unless apres == (carte.transmettre? ? ['Données utiles disponibles', false] : ['Données à partager :', true])

  apres
end

def parametres_masques(page, carte)
  zone = page.find("#recommandation_#{carte.id}")
  champ = zone.find("textarea[name='recommandation[parametres_a_saisir]']", visible: :all)
  masque = -> { zone.find(".fr-input-group:has(##{champ[:id]})", visible: :all)[:class].split.include?('fr-hidden') }
  averti = -> { zone.has_text?('Videz ce champ avant d’enregistrer', wait: 1) }
  initial = carte.transmettre? ? 'Partager des données' : 'Récupérer des données'
  lu_en = lambda do |valeur|
    zone.choose('Récupérer des données', allow_label_click: true)
    champ.set(valeur)
    zone.choose('Partager des données', allow_label_click: true)
    [masque.(), averti.()]
  end
  vide = lu_en.('')
  rempli = lu_en.('Vérif paramètres')
  zone.choose('Récupérer des données', allow_label_click: true)
  retour = [masque.(), averti.()]
  champ.set(carte.parametres_a_saisir.to_s)
  zone.choose(initial, allow_label_click: true)
  raise "paramètres vides #{vide}, remplis #{rempli}, retour #{retour}" unless [vide, rempli, retour] == [[true, false], [false, true], [false, false]]

  "vide=#{vide} rempli=#{rempli} retour=#{retour}"
end

def changer_l_ordre(page, ctx)
  methode = Verify.glisser(page, '#message-recommandations .fr-valid-text', 'déplacée en position 1') do
    page.visit("/admin/demarches/#{ctx[:demarche].id}/edit")
    Verify.deplier_les_cartes(page)
    page.assert_no_text 'Glissez une carte par sa poignée'
    page.click_button 'Changer l’ordre'
    page.assert_text 'Glissez une carte par sa poignée'
    page.assert_selector '#changer-l-ordre[aria-expanded=true]'
    poignees = page.all('.cartes-recommandees [data-poignee]', minimum: 2)
    ctx[:glissee] = poignees[1].find(:xpath, 'ancestor::li[1]')[:id]
    page.execute_script('arguments[0].scrollIntoView({ block: "center" })', poignees.first)
    [poignees[1], poignees.first]
  end
  raise 'mode « Changer l’ordre » refermé après le glisser' unless page.has_selector?('#changer-l-ordre[aria-expanded=true]') && page.has_selector?('.cartes-recommandees [data-poignee]')

  premiere = Verify.cartes_de_la_fiche(page).first[:id]
  en_base = "recommandation_#{fiche(ctx).find(&:niveau_2?).id}"
  raise "première carte #{premiere}, en base #{en_base}, glissée #{ctx[:glissee]}" unless [premiere, en_base].uniq == [ctx[:glissee]]

  Verify.evidence(DOSSIER, page, 'ordre-change', "methode=#{methode} message=#{page.find('#message-recommandations').text}")
  ranger_au_clavier(page, ctx)
end

def ranger_au_clavier(page, ctx)
  seconde = fiche(ctx).select(&:niveau_2?).second
  raise 'mention « Position » toujours affichée en mode « Changer l’ordre »' if page.find("#recommandation_#{seconde.id}").first('p').text.include?('osition')

  Verify.ranger_la_carte(page, seconde.solution, '1')
  premiere = Verify.cartes_de_la_fiche(page).first[:id]
  en_base = "recommandation_#{fiche(ctx).find(&:niveau_2?).id}"
  raise "première carte #{premiere}, en base #{en_base}, rangée #{seconde.id}" unless [premiere, en_base].uniq == ["recommandation_#{seconde.id}"]

  page.click_button 'Changer l’ordre'
  raise 'champ Position affiché hors du mode « Changer l’ordre »' if page.find('#cartes-recommandees').has_field?('Position', wait: 0)

  Verify.evidence(DOSSIER, page, 'ordre-clavier', "message=#{page.find('#message-recommandations').text} premiere=#{premiere} hors_mode=#{page.find("##{premiere}").first('p').text}")
end

def donnees_utiles(page, ctx)
  carte = ctx[:a_completer]
  fenetre = "donnees-utiles-recommandation_#{carte.id}"
  page.visit("/admin/demarches/#{ctx[:demarche].id}/edit")
  dialog = Verify.fenetre(page, "Ajouter / modifier une donnée utile pour #{carte.solution.libelle_admin.squish}")
  raise "fenêtre ouverte #{dialog[:id]}" unless dialog[:id] == "fenetre-#{fenetre}"

  glissee = glisser_une_donnee_utile(page, fenetre)
  ligne = dialog.first('form')
  nom = ligne.find('h3').text
  raise 'champ solution en double sous le titre, ou badge Masquée' if ligne.has_field?('Rechercher une solution', wait: 0) || ligne.has_css?('p.fr-badge', text: /Masquée/i, wait: 0)

  if ligne.has_button?('Changer la solution', wait: 0)
    ligne.click_button 'Changer la solution'
    raise 'le crayon n’ouvre pas la recherche remplie' unless ligne.find_field('Rechercher une solution').value == nom.squish
    ligne.click_button 'Annuler'
    raise 'Garder ne referme pas la recherche' unless ligne.has_no_field?('Rechercher une solution')
  end
  raise 'champ Position affiché hors du mode « Changer l’ordre »' if ligne.has_field?('Position', wait: 0)
  raise 'mention grise « Position » absente' unless ligne.first('p').text.match?(/\A(Position \d+|Sans position)\z/)
  raise 'Enregistrer actif sans rien à enregistrer' unless ligne.find('button[data-enregistrer-sur-place]').disabled?
  zone = "message-#{ligne[:id]}"
  ligne.fill_in 'En quoi cette API ou ce jeu de données est utile', with: 'Vérif commentaire'
  raise 'Enregistrer encore grisé après la saisie' if ligne.find('button[data-enregistrer-sur-place]').disabled?
  ligne.click_button 'Enregistrer'
  page.assert_selector "##{zone} .fr-valid-text", text: /#{Regexp.escape(nom)}.*enregistré.*\(\d\d:\d\d\)/
  raise 'message aussi en haut de la fenêtre ou derrière' unless ["message-#{fenetre}", 'message-recommandations'].all? { page.find("##{it}", visible: :all).text(:all).strip.empty? }
  page.assert_selector "dialog[open]#fenetre-#{fenetre}"
  focus = page.evaluate_script('document.activeElement.parentElement.id')
  raise "focus #{focus}, attendu #{zone}" unless focus == zone
  raise 'Enregistrer actif après l’enregistrement' unless page.find("##{ligne[:id]} button[data-enregistrer-sur-place]").disabled?

  au_clavier = position_au_clavier(page, fenetre)
  ajoutee = ajouter_une_donnee_utile(page, ctx, fenetre)
  page.find('dialog[open]').click_button 'Fermer'
  liste = page.find("#recommandation_#{carte.id}").all('.donnees-disponibles li').map { it.text.squish }
  raise "carte : #{liste}" unless liste.first&.start_with?(au_clavier) && liste.any? { it.start_with?(ajoutee) }

  Verify.evidence(DOSSIER, page, 'donnees-utiles', "message=#{zone} focus=#{focus} glissee_en_tete=#{glissee} au_clavier=#{au_clavier} ajoutee=#{ajoutee} carte=#{liste}")
end

def position_au_clavier(page, fenetre)
  dialog = page.find("dialog[open]#fenetre-#{fenetre}")
  lignes = dialog.all('form[data-deplacement]')
  return 'moins de deux données utiles' if lignes.size < 2

  dialog.click_button 'Changer l’ordre'
  derniere = lignes.last
  nom = derniere.find('h3').text
  raise 'mention grise « Position » encore affichée en mode « Changer l’ordre »' if derniere.first('p').text.include?('osition')
  derniere.fill_in('Position', with: '1').send_keys(:enter)
  page.assert_selector "#message-#{fenetre} .fr-valid-text", text: 'en position 1'
  raise "après la saisie, en tête : #{dialog.first('form[data-deplacement] h3').text}" unless dialog.has_css?('form[data-deplacement]:first-of-type h3', text: nom)

  dialog.click_button 'Changer l’ordre'
  raise 'champ Position encore affiché, mode refermé' if dialog.first('form[data-deplacement]').has_field?('Position', wait: 0)
  nom.squish
end

def glisser_une_donnee_utile(page, fenetre)
  dialog = page.find("dialog[open]#fenetre-#{fenetre}")
  titres = -> { dialog.all('form[data-deplacement] h3').map(&:text) }
  return 'moins de deux données utiles' if titres.call.size < 2

  dialog.click_button 'Changer l’ordre'
  dialog.assert_text 'Glissez une donnée utile par sa poignée'
  glissee = titres.call[1]
  Verify.glisser(page, "#message-#{fenetre} .fr-valid-text", 'en position 1') do
    poignees = dialog.all('[data-poignee]', minimum: 2)
    page.execute_script('arguments[0].scrollIntoView({ block: "center" })', poignees.first)
    [poignees[1], poignees.first]
  end
  raise "après le glisser, en tête : #{titres.call.first}, attendu #{glissee}" unless dialog.has_css?('form[data-deplacement]:first-of-type h3', text: glissee)

  dialog.click_button 'Changer l’ordre'
  glissee
end

def ajouter_une_donnee_utile(page, ctx, fenetre)
  libres = lu { Solution.where(id: ctx[:a_completer].solution.exposee_ids - fiche(ctx).map(&:solution_id)).map { it.libelle_admin.squish } }
  dialog = page.find("dialog[open]#fenetre-#{fenetre}")
  raise 'cadre d’ajout visible avant le clic' if dialog.has_css?('form.ajout-de-donnee-utile', wait: 0)
  dialog.find('button.carte-ajout', text: 'Ajouter une donnée utile').click
  raise 'bloc pointillé encore visible, cadre ouvert' if dialog.has_css?('button.carte-ajout', wait: 1)
  focus = page.evaluate_script('document.activeElement.id')
  raise "le bouton du haut ne mène pas à la recherche de l’ajout : #{focus}" unless focus == "#{fenetre}-nouvelle_recommandation_solution_id_filtre"

  vide = dialog.all('form').last
  proposees = page.evaluate_script("[...document.getElementById('modele-#{fenetre}').content.querySelectorAll('[data-choix-filtrable-nom]')].map((choix) => choix.dataset.choixFiltrableNom)")
  raise "choix #{proposees} pour #{libres}" unless proposees.sort == libres.sort

  Verify.choisir(vide, 'Solution (obligatoire)', proposees.first)
  vide.click_button 'Ajouter'
  page.assert_selector "#message-#{fenetre} .fr-valid-text", text: proposees.first
  proposees.first
end

def integrations(page, ctx)
  carte = ctx[:a_completer]
  cible = lu { Demarche.rattachement(fiche(ctx).select(&:niveau_2?), ctx[:demarche].integrations_proposees.to_a, &:integree_id)[carte] }
    .find { !it.id.in?(Demarche.find(ctx[:demarche].id).appliquer_brouillon.integration_ids) }
  Verify.deplier_les_cartes(page)
  avant = page.find("#recommandation_#{carte.id}").find('h4', text: /\AIntégrations/).text
  dialog = Verify.fenetre(page, "Ajouter / modifier une intégration pour #{carte.solution.libelle_admin.squish}")
  Verify.cocher_l_integration(dialog, cible)
  dialog.click_button 'Enregistrer'
  page.assert_text 'brouillon enregistré', wait: 15
  Verify.deplier_les_cartes(page)
  apres = page.find("#recommandation_#{carte.id}")
  apres.assert_text cible.integratrice.nom
  compte = apres.find('h4', text: /\AIntégrations/).text
  en_brouillon = lu { Demarche.find(ctx[:demarche].id).brouillon.to_h['integration_ids'].to_a.map(&:to_s) }
  raise "#{avant} puis #{compte}, brouillon #{en_brouillon}" unless compte == avant.sub(/\d+/) { (it.to_i + 1).to_s } && en_brouillon.include?(cible.id.to_s)

  Verify.evidence(DOSSIER, page, 'integrations', "avant=#{avant} apres=#{compte} cible=#{cible.libelle} brouillon_integration_ids=#{en_brouillon.size}")
end

def retirer(page, ctx)
  bouton = "Retirer #{ctx[:solution].libelle_admin}"
  attendue = Verify.question_de_suppression("Supprimer la recommandation #{ctx[:solution].libelle_admin} ?", true)
  Verify.refuser_la_suppression(page, bouton, attendue)
  page.assert_selector "#recommandation_#{ctx[:ajoutee].id}"
  page.accept_confirm(attendue) { page.click_button bouton }
  page.assert_selector '#message-recommandations .fr-valid-text', text: 'supprimé'
  page.assert_no_selector "#recommandation_#{ctx[:ajoutee].id}"
  focus = page.evaluate_script("document.activeElement.closest('#message-recommandations')?.textContent?.trim()")
  raise "focus perdu après suppression (#{Verify.focus_sur(page).inspect})" unless focus&.include?('supprimé')
  raise 'recommandation encore en base' if lu { Recommandation.exists?(ctx[:ajoutee].id) }

  Verify.evidence(DOSSIER, page, 'retiree', "confirmation=#{attendue.inspect} focus=#{focus}")
end

def page_publique(page, ctx)
  apres = cartes_publiques(page, ctx[:demarche])
  raise "page publique changée : #{ctx[:cartes].size} cartes avant, #{apres.size} après" unless apres == ctx[:cartes]

  Verify.evidence(DOSSIER, page, 'page-publique', "inchangee=true cartes=#{apres.size}")
end

def etroit(page, ctx)
  page.current_window.resize_to(375, 812)
  page.visit("/admin/demarches/#{ctx[:demarche].id}/edit")
  Verify.deplier_les_cartes(page)
  defilement = page.evaluate_script('document.documentElement.scrollWidth > innerWidth')
  raise 'défilement horizontal à 375 px' if defilement

  Verify.evidence(DOSSIER, page, 'etroit-375', "defilement_horizontal=#{defilement}")
ensure
  page.current_window.resize_to(1280, 1024)
end

def changer_la_solution(page, ctx)
  autre = lu { Solution.where(categorie: 'api').where.not(id: ctx[:demarche].recommandations.select(:solution_id)).reject(&:privee?).first }
  carte = page.find("#recommandation_#{ctx[:ajoutee].id}")
  carte.click_button "Changer la solution #{ctx[:solution].libelle_admin}"
  Verify.choisir(carte, 'Solution recommandée', autre.libelle_admin.squish)
  carte.click_button 'Valider la solution'
  page.assert_selector "#message-solution_recommandation_#{ctx[:ajoutee].id} .fr-valid-text", text: autre.libelle_admin.squish
  carte = page.find("#recommandation_#{ctx[:ajoutee].id}")
  raise 'titre non changé ou composant resté ouvert' unless carte.has_css?('h3', text: autre.libelle_admin.squish) && carte.has_no_field?('Rechercher une solution')

  focus = page.evaluate_script('document.activeElement.parentElement.id')
  ctx[:solution] = autre
  Verify.evidence(DOSSIER, page, 'solution-changee', "titre=#{carte.find('h3').text} focus=#{focus} en_base=#{lu { ctx[:ajoutee].reload.solution.libelle_admin }}")
end

def remettre(ctx)
  lu do
    Demarche.where(id: ctx[:demarche].id).update_all(brouillon: ctx[:brouillon])
    ctx[:demarche].recommandations.where.not(id: ctx[:avant].keys).destroy_all
    ctx[:avant].each { |id, attributs| Recommandation.where(id:).update_all(attributs) }
  end
end

Verify.drive(__FILE__) do |page|
  ctx = contexte
  ctx[:cartes] = cartes_publiques(page, ctx[:demarche])
  Verify.login(page)
  Verify.check('Cards') { cartes(page, ctx) }
  Verify.check('Modify') { modifier(page, ctx) }
  Verify.check('Content') { contenu(page, ctx) }
  Verify.check('Choices') { choix(page, ctx) }
  Verify.check('Error') { erreur(page) }
  Verify.check('Add') { ajouter(page, ctx) }
  Verify.check('Change solution') { changer_la_solution(page, ctx) }
  Verify.check('Order') { changer_l_ordre(page, ctx) }
  Verify.check('Données utiles') { donnees_utiles(page, ctx) }
  Verify.check('Intégrations') { integrations(page, ctx) }
  Verify.check('Remove') { retirer(page, ctx) }
  Verify.check('Public page') { page_publique(page, ctx) }
  Verify.check('Narrow') { etroit(page, ctx) }
  Verify.check('Proof') { Verify.logout(page) }
ensure
  remettre(ctx) if ctx
end
