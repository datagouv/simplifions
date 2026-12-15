require_relative '../harness'

DOSSIER = 'donnees-par-un-autre-chemin'.freeze
EN_PRODUCTION = '✅ en production'.freeze

def prefixe = "Vérif verify-map #{Verify.browser}"
def slug(nom) = "verif-verify-map-#{Verify.browser}-#{nom}"
def lu(&) = ActiveRecord::Base.uncached(&)

def solution(nom, categorie, **attributs) = Solution.create!(nom: "#{prefixe} #{nom}", categorie:, **attributs)
def visible(nom, categorie) = solution(nom, categorie, slug: slug(nom.parameterize), visible: true)
def integre(integratrice, integree, demarches: []) = Integration.create!(integratrice:, integree:, type_integration: 'consomme', statut: EN_PRODUCTION, demarches:)
def recommande(demarche, solution, niveau) = Recommandation.create!(demarche:, solution:, niveau:, visible: true, ordre: 1)
def via_la_source(ctx) = "via la source directement (#{ctx[:source].nom})"

def creer_le_cas
  ctx = { demarche: Demarche.create!(nom: "#{prefixe} chemins", slug: slug('chemins'), visible: true) }
  ctx[:bouquet] = solution('bouquet', 'brique_logicielle', slug: slug('bouquet'), visible: true, organisations: [Organisation.where(public_ou_prive: 'Public').order(:id).first!])
  ctx[:api_a] = solution('API redistribuée', 'api', datagouv_organisation: 'DINUM')
  ctx[:api_b] = solution('API par la brique', 'api')
  recommander_le_bouquet(ctx)
  creer_les_chemins(ctx)
end

def recommander_le_bouquet(ctx)
  recommande(ctx[:demarche], ctx[:bouquet], :niveau_2)
  [ctx[:api_a], ctx[:api_b]].each do |api|
    Integration.create!(integratrice: ctx[:bouquet], integree: api, type_integration: 'expose')
    recommande(ctx[:demarche], api, :niveau_1)
  end
end

def creer_les_chemins(ctx)
  ctx[:source] = solution('SI source', 'systeme_source')
  Integration.create!(integratrice: ctx[:api_a], integree: ctx[:source], type_integration: 'redistribue')
  ctx[:portail] = visible('portail', 'site_de_consultation')
  integre(ctx[:portail], ctx[:source], demarches: [ctx[:demarche]])
  creer_le_site(ctx)
  creer_le_chemin_par_la_brique(ctx)
end

def creer_le_site(ctx)
  ctx[:site] = visible('site', 'site_de_consultation')
  [ctx[:api_b], ctx[:source]].each { integre(ctx[:site], it, demarches: [ctx[:demarche]]) }
end

def api_publiee_de_la_brique = solution('API publiée de la brique', 'api', visible: true, uid_datagouv: slug('api-c'))

def creer_le_chemin_par_la_brique(ctx)
  ctx[:brique] = visible('brique de dématérialisation des marchés', 'brique_logicielle')
  integre(ctx[:brique], ctx[:api_b], demarches: [ctx[:demarche]])
  integre(ctx[:brique], ctx[:api_c] = api_publiee_de_la_brique)
  creer_les_logiciels(ctx)
end

def creer_les_logiciels(ctx)
  ctx[:logiciel] = visible('logiciel', 'logiciel_metier_cle_en_main')
  [ctx[:brique], ctx[:api_c]].each { integre(ctx[:logiciel], it) }
  creer_le_logiciel_en_double(ctx)
end

def creer_le_logiciel_en_double(ctx)
  ctx[:double] = visible('éditeur en double', 'logiciel_metier_cle_en_main')
  integre(ctx[:double], ctx[:api_b], demarches: [ctx[:demarche]])
  integre(ctx[:double], ctx[:brique])
  ctx
end

def nettoyer
  Demarche.where('nom LIKE ?', "#{prefixe}%").destroy_all
  Solution.where('nom LIKE ?', "#{prefixe}%").destroy_all
end

def carte_du_bouquet(page, ctx) = page.find('#donnees-disponibles .reco-card', text: ctx[:bouquet].nom)

def carte_deployee(page, ctx, nom)
  oeil = carte_du_bouquet(page, ctx).find('button', text: "Voir les données intégrées par #{nom}", visible: :all)
  bouton = carte_du_bouquet(page, ctx).find("button.fr-accordion__btn[aria-controls='#{oeil.ancestor('.fr-collapse', visible: :all)[:id]}']")
  bouton.click if bouton['aria-expanded'] == 'false'
  oeil.ancestor('.solution-integratrice-card')
end

def carte_de_la_source(page, ctx)
  page.visit("/demarches/#{ctx[:demarche].slug}")
  texte = carte_deployee(page, ctx, ctx[:portail].nom).text.squish
  raise "carte du portail : #{texte}" unless texte.include?('1/2') && texte.include?("Via la source directement (#{ctx[:source].nom})")

  Verify.evidence(DOSSIER, page, 'carte-source', "carte=#{texte.inspect}")
end

def lien_vers_la_brique(page, ctx)
  lien = carte_deployee(page, ctx, ctx[:logiciel].nom).find("a[href='/solutions/#{ctx[:brique].slug}']")
  raise "lien #{lien.text.inspect} / #{lien['aria-label'].inspect}" unless lien.text.end_with?('…') && lien['aria-label'] == ctx[:brique].nom

  lien
end

def infobulle_au_survol(page, lien)
  page.scroll_to(lien, align: :center)
  lien.hover
  page.find(".fr-tooltip--shown##{lien['aria-describedby']}", visible: :all).text(:all).squish
end

def carte_de_la_brique(page, ctx)
  lien = lien_vers_la_brique(page, ctx)
  infobulle = infobulle_au_survol(page, lien)
  raise "infobulle #{infobulle.inspect}" unless infobulle == ctx[:brique].nom

  Verify.evidence(DOSSIER, page, 'carte-brique', "lien=#{lien.text.inspect} aria_label=#{lien['aria-label'].inspect} infobulle=#{infobulle.inspect}")
end

def en_direct_et_via(ctx) = "API « #{ctx[:bouquet].nom} » et via"

def carte_en_double(page, ctx)
  carte = carte_deployee(page, ctx, ctx[:double].nom)
  texte = carte.text.squish
  raise "carte en double : #{texte}" unless texte.include?(en_direct_et_via(ctx)) && carte.has_link?(href: "/solutions/#{ctx[:brique].slug}")

  Verify.evidence(DOSSIER, page, 'carte-en-double', "carte=#{texte.inspect}")
end

def ligne_de_l_api(page, ctx)
  oeil = carte_deployee(page, ctx, ctx[:portail].nom).find('button.solution-integratrice-card__oeil')
  oeil.click
  page.find("dialog##{oeil['aria-controls']}[open]").find('li', text: ctx[:api_a].nom)
end

def ligne_repliee(page, ctx)
  ligne = ligne_de_l_api(page, ctx)
  mention = ligne.find('summary .mention-du-chemin').text.squish
  raise "mention repliée #{mention.inspect}" unless mention == via_la_source(ctx)

  Verify.evidence(DOSSIER, page, 'ligne-repliee', "mention=#{mention.inspect}")
  ligne
end

def fond_du_bloc(page) = page.evaluate_script("getComputedStyle(document.querySelector('details[open] .fr-background-alt--grey')).backgroundColor")

def phrase_attendue(ctx) = "La solution #{ctx[:portail].nom} récupère les informations de cette API, en étant branchée à la source directement (#{ctx[:source].nom})"

def ligne_depliee(page, ctx, ligne)
  ligne.find('summary').click
  ligne.assert_no_selector('summary .mention-du-chemin')
  phrase = ligne.find('details[open] > div > .fr-background-alt--grey').text.squish
  attendue = phrase_attendue(ctx)
  raise "bloc #{phrase.inspect} fond #{fond_du_bloc(page)}" unless phrase == attendue && fond_du_bloc(page) != 'rgba(0, 0, 0, 0)'

  Verify.evidence(DOSSIER, page, 'ligne-depliee', "phrase=#{phrase.inspect} fond=#{fond_du_bloc(page)} mention_sous_le_nom=masquee")
  page.send_keys(:escape)
end

def tableau_comparatif(page)
  page.assert_no_selector('dialog[open]')
  Verify.onglet(page, 'Solutions ayant intégré ces données')
  panneau = page.find('#solutions-integratrices.fr-tabs__panel--selected')
  panneau.choose('Tableau comparatif', allow_label_click: true)
  panneau
end

def cellule_du_tableau(page, ctx)
  ligne = tableau_comparatif(page).find('table tr', text: ctx[:portail].nom)
  mention = ligne.find('.mention-du-chemin').text.squish
  raise "cellule #{mention.inspect}" unless mention == via_la_source(ctx)

  double = cellule_en_double(page, ctx)
  Verify.evidence(DOSSIER, page, 'tableau', "ligne=#{ligne.text.squish.inspect} cellule_en_double=#{double.inspect}")
end

def cellule_en_double(page, ctx)
  double = page.find('table tr', text: ctx[:double].nom).find('.mention-du-chemin').text.squish
  raise "cellule en double #{double.inspect}" unless double.start_with?(en_direct_et_via(ctx))

  double
end

def ajouter_la_ligne_de_source(page, source)
  ligne = 'la nouvelle ligne de « Sources redistribuées »'
  Verify.choisir(page, "API ou jeu de données de #{ligne} (obligatoire)", source.libelle_admin)
  page.click_button "Ajouter #{ligne}"
  page.assert_selector('#onglet-sources', text: 'Sources redistribuées (2)')
end

def ouvrir_les_sources(page, api)
  Verify.login(page)
  page.visit("/admin/solutions/#{api.id}/edit")
  page.assert_selector('#onglet-sources', text: 'Sources redistribuées (1)')
  Verify.onglet(page, 'Sources redistribuées')
end

def ajouter_une_source(page, ctx)
  source = solution('second SI source', 'systeme_source')
  ouvrir_les_sources(page, ctx[:api_a])
  ajouter_la_ligne_de_source(page, source)
  sources = lu { Integration.redistribue.where(integratrice: ctx[:api_a]).pluck(:integree_id) }
  raise "sources en base #{sources}" unless sources.sort == [ctx[:source].id, source.id].sort

  fiche_de_la_source(page, ctx, sources)
end

def fiche_de_la_source(page, ctx, sources)
  page.visit("/admin/solutions/#{ctx[:source].id}/edit")
  page.assert_selector('.fr-tabs__tab', text: 'API qui la redistribuent (1)')
  raise 'bouton Publier sur un SI source' if page.has_button?('Publier', wait: 0)

  Verify.evidence(DOSSIER, page, 'admin-sources', "sources_en_base=#{sources.size} onglet_source='API qui la redistribuent (1)' publier=absent")
end

def section_des_cas_d_usage(page) = page.find('#cas-usages-simplifiables').find(:xpath, '..')

def page_du_logiciel(page, ctx)
  page.visit("/solutions/#{ctx[:logiciel].slug}")
  section = section_des_cas_d_usage(page)
  raise "cas d'usage #{section.text.squish.inspect}" unless section.has_text?(ctx[:demarche].nom) && section.has_link?('Comparer avec les autres solutions')

  Verify.evidence(DOSSIER, page, 'page-logiciel', "cas_d_usage=#{section.text.squish.inspect}")
end

def tuile_du_site(integratrices, ctx) = integratrices.find('li', text: ctx[:site].nom, visible: :all).find('.cas-usage-card', text: ctx[:demarche].nom, visible: :all).text(:all).squish

def section_des_donnees(page) = page.find('#donnees-api-utilisees').find(:xpath, '..')

def tuile_de_la_brique(page, brique)
  tuile = section_des_donnees(page).find('.solution-integratrice-card', text: "Via la brique logicielle « #{brique.nom} »")
  raise 'bouton Voir la fiche' unless tuile.has_link?("Voir la fiche #{brique.nom}", href: "/solutions/#{brique.slug}")

  tuile
end

def deplier_les_donnees(page, tuile, ctx)
  bouton = tuile.find('button.fr-accordion__btn', text: "utilisable par « #{ctx[:logiciel].nom} »")
  raise "accordéon déjà ouvert : #{bouton.text.inspect}" unless bouton['aria-expanded'] == 'false'

  page.scroll_to(bouton, align: :center)
  bouton.click
  tuile.find('h5', text: ctx[:api_c].nom)
  bouton.text.squish
end

def premiere_carte(page, ctx)
  directe = section_des_donnees(page).first('h3').text.squish
  raise "première carte #{directe.inspect}" unless directe == ctx[:api_c].nom

  directe
end

def donnees_du_logiciel(page, ctx)
  page.visit("/solutions/#{ctx[:logiciel].slug}")
  directe = premiere_carte(page, ctx)
  tuile = tuile_de_la_brique(page, ctx[:brique])
  libelle = deplier_les_donnees(page, tuile, ctx)
  Verify.evidence(DOSSIER, page, 'donnees-logiciel', "premiere_carte=#{directe.inspect} accordeon=#{libelle.inspect} replie_au_depart=oui carte_apres_depliage=oui")
end

def page_du_bouquet(page, ctx)
  page.visit("/solutions/#{ctx[:bouquet].slug}")
  integratrices = page.find('#solutions-integratices')
  tuile = tuile_du_site(integratrices, ctx)
  raise "tuile #{tuile.inspect}" unless tuile.include?('2/2')
  raise 'portail listé sur la page du bouquet' if integratrices.text(:all).include?(ctx[:portail].nom)

  Verify.evidence(DOSSIER, page, 'page-bouquet', "tuile_du_site=#{tuile.inspect} portail=absent")
end

def onglet_des_solutions(page, ctx)
  Verify.login(page)
  page.visit("/admin/solutions/#{ctx[:logiciel].id}/edit")
  page.assert_selector('[role=tab]', text: 'API et données intégrées (1)')
  page.assert_selector('[role=tab]', text: 'Solutions qu’elle intègre (1)')
  Verify.onglet(page, 'Solutions qu’elle intègre')
  panneau = page.find('.fr-tabs__panel--selected')
  raise "onglet #{panneau.text.squish.inspect}" unless panneau.has_checked_field?(ctx[:brique].libelle_admin, visible: :all)

  Verify.evidence(DOSSIER, page, 'admin-solutions-integrees', "brique_dans='Solutions qu’elle intègre (1)' api_et_donnees='(1) : son API en direct'")
end

def page_de_la_redistribution(page, ctx)
  redistribution = lu { Integration.redistribue.find_by!(integratrice: ctx[:api_a], integree: ctx[:source]) }
  Verify.login(page)
  page.visit("/admin/integrations/#{redistribution.id}/edit")
  page.assert_selector('p', text: 'Redistribuée')
  raise 'statut ou démarches proposés' if page.has_select?('Statut', wait: 0) || page.has_css?('input[name="integration[demarche_ids][]"]', visible: :all, wait: 0)

  Verify.evidence(DOSSIER, page, 'admin-redistribution', 'statut=absent demarches=absentes')
  Verify.logout(page)
end

def chemins_lus(carte, solutions) = solutions.to_h { [it.nom, carte.chemins[it.id].values.map { |chemin| chemin.via.map(&:nom) }] }

def preuve(page, ctx)
  carte = lu { Recommandation.find_by!(demarche: ctx[:demarche], solution: ctx[:bouquet]) }
  couvertures = carte.couvertures.transform_keys { Solution.find(it).nom }
  page.visit("/demarches/#{ctx[:demarche].slug}")
  Verify.evidence(DOSSIER, page, 'preuve', "couvertures=#{couvertures} chemins=#{chemins_lus(carte, [ctx[:portail], ctx[:logiciel]])}")
end

def carte_en_double_sans_la_brique(page, ctx)
  double = carte_deployee(page, ctx, ctx[:double].nom).text.squish
  raise "carte en double #{double.inspect}" unless double.include?('1/2') && double.exclude?(' et via')

  double
end

def nouvelle_session(page)
  page.quit
  Verify.session
end

def ni_brique_ni_logiciel(page, ctx)
  raise 'brique masquée nommée sur la page' if page.html.include?(ctx[:brique].nom)
  raise 'logiciel listé sans autre donnée' if carte_du_bouquet(page, ctx).text(:all).include?(ctx[:logiciel].nom)
end

def brique_masquee(page, ctx)
  ctx[:brique].update!(visible: false)
  page.visit("/demarches/#{ctx[:demarche].slug}")
  ni_brique_ni_logiciel(page, ctx)
  double = carte_en_double_sans_la_brique(page, ctx)
  Verify.evidence(DOSSIER, page, 'brique-masquee', "brique=absente logiciel=absent carte_en_double=#{double.inspect}")
ensure
  ctx[:brique].update!(visible: true)
end

def brique_publiee(page, ctx)
  page.visit("/demarches/#{ctx[:demarche].slug}")
  carte = carte_deployee(page, ctx, ctx[:logiciel].nom)
  carte.assert_text('1/2')
  texte = carte.text.squish
  raise "carte du logiciel #{texte.inspect}" unless texte.include?('Via ')

  Verify.evidence(DOSSIER, page, 'brique-publiee', "carte_du_logiciel=#{texte.inspect}")
end

Verify.drive(__FILE__) do |page|
  nettoyer
  ctx = creer_le_cas
  Verify.check('Source card') { carte_de_la_source(page, ctx) }
  Verify.check('Brique card') { carte_de_la_brique(page, ctx) }
  Verify.check('Double card') { carte_en_double(page, ctx) }
  ligne = Verify.check('Folded row') { ligne_repliee(page, ctx) }
  Verify.check('Unfolded row') { ligne_depliee(page, ctx, ligne) }
  Verify.check('Table') { cellule_du_tableau(page, ctx) }
  Verify.check('Logiciel page') { page_du_logiciel(page, ctx) }
  Verify.check('Logiciel data') { donnees_du_logiciel(page, ctx) }
  Verify.check('Bouquet page') { page_du_bouquet(page, ctx) }
  Verify.check('Admin sources') { ajouter_une_source(page, ctx) }
  Verify.check('Admin solutions tab') { onglet_des_solutions(page, ctx) }
  Verify.check('Redistribution page') { page_de_la_redistribution(page, ctx) }
  Verify.check('Proof') { preuve(page, ctx) }
  Verify.check('Hidden brique') { brique_masquee(page = nouvelle_session(page), ctx) }
  Verify.check('Published brique') { brique_publiee(page = nouvelle_session(page), ctx) }
ensure
  nettoyer
end
