require_relative '../harness'

DOSSIER = 'admin-integrations-en-ligne'.freeze
INTEGRE = 'la nouvelle ligne de « API et données intégrées »'.freeze
SOLUTIONS = 'la nouvelle ligne de « Solutions qu’elle intègre »'.freeze
L_INTEGRENT = 'la nouvelle ligne de « Solutions qui l’intègrent »'.freeze
BROUILLON_ENREGISTRE = 'brouillon enregistré, non publié'.freeze
AJOUTEE = 'Ajoutée au brouillon'.freeze
RETIREE = 'Retirée · à publier'.freeze
BANDEAU_PUBLIEE = 'Solution publiée : un changement de ligne attend « Publier le brouillon » ; « Abandonner le brouillon » le défait.'.freeze
BANDEAU_MASQUEE = 'Solution masquée : « Enregistrer » met en ligne tout de suite, sauf une ligne vers une solution publiée, qui attend la publication de celle-ci.'.freeze
PANNEAU = 'aside.admin-panneau'.freeze
REDIRECTION_LENTE = 60

def prefixe = "Vérif verify-map #{Verify.browser}"

def lu(&) = ActiveRecord::Base.uncached(&)

def api_non_integree(solution)
  Solution.categorie_api.where.not(id: [solution.id, *solution.integrations_comme_integratrice.pluck(:integree_id)]).order(:id).first
end

def integratrice_absente(solution)
  Solution.where.not(categorie: 'api').where.not(id: [solution.id, *solution.integrations_comme_integree.pluck(:integratrice_id)]).order(:id).first
end

def libre_de_brouillon?(solution) = solution.brouillon.nil? && !Integration.portees_par(solution).exists?

def integration_en_ligne(solution)
  solution.integrations_comme_integratrice.consomme.en_production.par_libelle_admin_de(:integree).find { it.integree.visible? && it.integree.uid_datagouv.present? }
end

def contexte
  solution = Solution.visibles.where.not(categorie: 'api').select { libre_de_brouillon?(it) && integration_en_ligne(it) }.max_by { it.integrations_comme_integratrice.count }
  integration = integration_en_ligne(solution)
  { solution:, integration:, statut: integration.statut, nouveau: (Integration::STATUTS - [integration.statut]).first, autre: integration.integree,
    nom: "l’intégration #{integration.libelle}", api: api_non_integree(solution), integratrice: integratrice_absente(solution) }
end

def solutions_jetables(ctx)
  masquee = Solution.create!(nom: "#{prefixe} A", categorie: 'logiciel_metier_cle_en_main')
  masquee_api = Solution.create!(nom: "#{prefixe} B", categorie: 'api')
  raise 'une solution de vérif est publiée' if masquee.visible? || masquee_api.visible?

  ctx.merge!(masquee:, masquee_api:, publiee: Solution.create!(nom: "#{prefixe} P", categorie: 'logiciel_metier_cle_en_main', visible: true),
             api_publiee: Solution.create!(nom: "#{prefixe} Q", categorie: 'api', visible: true),
             autre_publiee: Solution.create!(nom: "#{prefixe} R", categorie: 'logiciel_metier_cle_en_main', visible: true))
  ctx[:integration_masquee] = Integration.create!(integratrice: masquee, integree: masquee_api, type_integration: 'consomme')
  ctx[:integration_mixte] = Integration.create!(integratrice: masquee, integree: ctx[:api_publiee], type_integration: 'consomme')
  ctx[:integration_publiee] = Integration.create!(integratrice: ctx[:publiee], integree: ctx[:api_publiee], type_integration: 'consomme', statut: Integration::STATUTS.first)
end

def libelles_des_onglets(page)
  %w[api-fournies api-integrees integratrices].map { page.find("#onglet-#{it}").text }
end

def libelles_attendus(nombres, ajoutees)
  [
    "API/jeu de données fournis (#{nombres[:fournies]})", "API et données intégrées (#{nombres[:integrees] + ajoutees})",
    "Solutions qui l’intègrent (#{nombres[:integratrices] + ajoutees})"
  ]
end

def onglets_a_jour(page, ctx, ajoutees)
  lus = libelles_des_onglets(page)
  attendus = libelles_attendus(ctx[:nombres], ajoutees)
  raise "onglets #{lus} au lieu de #{attendus}" unless lus == attendus

  lus
end

def compter(solution)
  lu { [solution.integrations_comme_integratrice.count, solution.integrations_comme_integree.count] }
end

def onglet_integrees(page, solution, onglet = 'api-integrees')
  page.visit("/admin/solutions/#{solution.id}/edit?onglet=#{onglet}")
end

def statut_du_champ(page, nom) = page.find_field("Statut de #{nom}").value

def donnee_publique?(page, solution, uid)
  page.visit("/solutions/#{solution.slug}")
  page.assert_selector 'h1'
  page.html.include?(uid)
end

def focus_sur_le_bouton(page, texte)
  page.document.synchronize do
    lu = page.evaluate_script("document.activeElement.textContent.replace(/\\s+/g, ' ').trim()")
    raise Capybara::ExpectationNotMet, "focus sur #{lu.inspect} au lieu de #{texte.inspect}" unless lu == texte

    lu
  end
end

def changer_le_statut(page, ctx)
  onglet_integrees(page, ctx[:solution])
  page.find("tr#integration_#{ctx[:integration].id}").assert_selector "button[aria-disabled=true]", text: "Enregistrer"
  fin = page.all("tr#integration_#{ctx[:integration].id} .ligne-des-actions > *").last(3).map { it[:class].include?('fr-icon-delete-line') ? 'poubelle' : it.text(:all).squish.split.first }
  raise "fin des actions #{fin}" unless fin == %w[Voir Enregistrer poubelle]
  page.select ctx[:nouveau], from: "Statut de #{ctx[:nom]}"
  page.find("tr#integration_#{ctx[:integration].id}").assert_selector "button[aria-disabled=false]", text: "Enregistrer"
  raise 'la ligne a marqué la fiche' unless Verify.enregistrer_desactive?(page)
end

def modifier_le_statut(page, ctx)
  raise 'donnée absente du site avant le changement' unless donnee_publique?(page, ctx[:solution], ctx[:autre].uid_datagouv)

  changer_le_statut(page, ctx)
  page.click_button "Enregistrer #{ctx[:nom]}"
  page.assert_selector '#message-integrations .fr-valid-text', text: BROUILLON_ENREGISTRE
  page.find("tr#integration_#{ctx[:integration].id}").assert_selector "button[aria-disabled=true]", text: "Enregistrer"
  focus = Verify.focus_sur(page)
  raise "focus perdu après enregistrement (#{focus.inspect})" unless focus == "enregistrer_integration_#{ctx[:integration].id}"

  panneau_a_jour(page)
  preuve_du_statut(page, ctx)
end

def preuve_du_statut(page, ctx)
  en_base, brouillon = lu { [ctx[:integration].reload.statut, ctx[:integration].brouillon.to_h] }
  raise "base #{en_base.inspect} #{brouillon}" unless en_base == ctx[:statut] && brouillon.values_at('statut', 'porteuse_id') == [ctx[:nouveau], ctx[:solution].id]

  sur_la_fiche = statut_apres_rechargement(page, ctx)
  ailleurs = statut_sur_l_autre_fiche(page, ctx)
  en_ligne = donnee_publique?(page, ctx[:solution], ctx[:autre].uid_datagouv)
  raise "statut #{sur_la_fiche.inspect} sur la fiche, #{ailleurs.inspect} sur l’autre, en ligne #{en_ligne}" unless [sur_la_fiche, ailleurs, en_ligne] == [ctx[:nouveau], ctx[:statut], true]
end

def statut_apres_rechargement(page, ctx)
  onglet_integrees(page, ctx[:solution])
  statut_du_champ(page, ctx[:nom]).tap do |statut|
    Verify.evidence(DOSSIER, page, 'ligne-brouillon', "statut_en_base=#{ctx[:statut].inspect} statut_sur_la_fiche=#{statut.inspect} brouillon=#{lu { ctx[:integration].reload.brouillon }}")
  end
end

def statut_sur_l_autre_fiche(page, ctx)
  onglet_integrees(page, ctx[:autre], 'integratrices')
  ligne = la_ligne(page, ctx[:integration])
  texte = ligne.text(:all).squish
  attente = "En attente dans le brouillon de #{ctx[:solution].libelle_admin}"
  raise "ligne de l’autre fiche : #{texte.inspect}" unless texte.include?(attente) && ligne.all('select, button', visible: :all).empty?

  Verify.evidence(DOSSIER, page, 'autre-fiche', "ligne_sur_l_autre_fiche=#{texte.inspect}")
  ctx[:statut] if texte.include?(ctx[:statut])
end

def boutons_du_panneau(page) = page.find(PANNEAU).all('button', visible: :all).map { it.text(:all).squish }

def panneau_a_jour(page)
  page.assert_selector "#{PANNEAU} button", text: 'Publier le brouillon'
  page.assert_selector "#{PANNEAU} button[data-enregistrer]:not([hidden])[disabled]"
  manquants = ['Publier le brouillon', 'Abandonner le brouillon'] - boutons_du_panneau(page)
  raise "panneau sans rechargement, boutons absents #{manquants}" if manquants.any?

  Verify.evidence(DOSSIER, page, 'panneau-sur-place', "boutons=#{boutons_du_panneau(page)}")
end

def solution_en_brouillon(page, ctx)
  onglet_integrees(page, ctx[:solution])
  page.assert_selector '#onglet-api-integrees-panneau p', text: BANDEAU_PUBLIEE
  manquants = ['Publier le brouillon', 'Abandonner le brouillon'] - boutons_du_panneau(page)
  raise "boutons absents #{manquants}" if manquants.any?

  Verify.evidence(DOSSIER, page, 'fiche-brouillon', "boutons=#{boutons_du_panneau(page)} en_brouillon=#{lu { ctx[:solution].en_brouillon? }}")
  dans_la_liste_et_l_accueil(page, ctx)
end

def dans_la_liste_et_l_accueil(page, ctx)
  Verify.rubrique(page, 'Solutions')
  Verify.ouvrir_les_filtres_et_choisir(page, 'En brouillon')
  page.assert_current_path(/etat=brouillons/, url: true)
  page.assert_selector "nav[aria-label='Liste des solutions'] li a", text: /#{Regexp.escape(ctx[:solution].nom)}[\s\S]*brouillon/i
  Verify.evidence(DOSSIER, page, 'liste-brouillon', "solution=#{ctx[:solution].nom}")
  page.visit('/admin')
  page.assert_selector 'section[aria-labelledby="a-reprendre"] li', text: /#{Regexp.escape(ctx[:solution].nom)}[\s\S]*1 intégration à publier/
  Verify.evidence(DOSSIER, page, 'accueil-brouillon', "solution=#{ctx[:solution].nom} ligne=1 intégration à publier")
end

def abandonner_le_brouillon_de(page, solution)
  onglet_integrees(page, solution)
  page.accept_confirm { page.find(PANNEAU).click_button 'Abandonner le brouillon' }
  page.assert_text 'abandonné', wait: REDIRECTION_LENTE
  page.assert_no_selector "#{PANNEAU} button", text: 'Abandonner le brouillon'
end

def abandonner_le_statut(page, ctx)
  abandonner_le_brouillon_de(page, ctx[:solution])
  en_base, brouillon = lu { [ctx[:integration].reload.statut, ctx[:integration].brouillon] }
  onglet_integrees(page, ctx[:solution])
  sur_la_fiche = statut_du_champ(page, ctx[:nom])
  raise "après l’abandon : base #{en_base.inspect} #{brouillon.inspect}, fiche #{sur_la_fiche.inspect}" unless [en_base, brouillon, sur_la_fiche] == [ctx[:statut], nil, ctx[:statut]]

  etat_revenu(ctx)
  Verify.evidence(DOSSIER, page, 'statut-abandonne', "statut_en_base=#{en_base.inspect} statut_sur_la_fiche=#{sur_la_fiche.inspect} brouillon=#{brouillon.inspect}")
end

def la_ligne(page, integration) = page.find("tr#integration_#{integration.id}")

def retirer_la_ligne(page, ctx)
  onglet_integrees(page, ctx[:solution])
  poubelle = "Supprimer #{ctx[:nom]}"
  page.accept_confirm("#{poubelle} ?") { page.click_button poubelle }
  page.assert_selector '#message-integrations .fr-valid-text', text: BROUILLON_ENREGISTRE
  page.assert_selector "tr#integration_#{ctx[:integration].id}.retiree"
  ligne = la_ligne(page, ctx[:integration])
  vu = [ligne.all('s').map(&:text), ligne.all('.fr-badge').map { it.text(:all).squish }, ligne.all('button').map { it.text(:all).squish }]
  attendu = [[ctx[:autre].libelle_admin], [RETIREE], ["Remettre #{ctx[:nom]}"]]
  raise "ligne retirée #{vu} au lieu de #{attendu}" unless vu == attendu

  focus_sur_le_bouton(page, "Remettre #{ctx[:nom]}")
  preuve_du_retrait(page, ctx, vu)
end

def preuve_du_retrait(page, ctx, vu)
  existe, brouillon = lu { [Integration.exists?(ctx[:integration].id), ctx[:integration].reload.brouillon.to_h] }
  raise "retrait : base #{existe} #{brouillon}" unless existe && brouillon.values_at('retiree', 'porteuse_id') == ['1', ctx[:solution].id]

  en_ligne = donnee_publique?(page, ctx[:solution], ctx[:autre].uid_datagouv)
  raise 'donnée retirée du site avant la publication' unless en_ligne

  onglet_integrees(page, ctx[:solution])
  onglets_a_jour(page, ctx, 0)
  Verify.evidence(DOSSIER, page, 'ligne-retiree', "ligne=#{vu} brouillon=#{brouillon} en_ligne=#{en_ligne}")
end

def remettre_la_ligne(page, ctx)
  onglet_integrees(page, ctx[:solution])
  page.click_button "Remettre #{ctx[:nom]}"
  page.assert_no_selector "tr#integration_#{ctx[:integration].id}.retiree"
  page.assert_selector "tr#integration_#{ctx[:integration].id} select"
  focus = focus_sur_le_bouton(page, "Supprimer #{ctx[:nom]}")
  brouillon = lu { ctx[:integration].reload.brouillon }
  raise "après Remettre : brouillon #{brouillon.inspect}" unless brouillon.nil? && !lu { ctx[:solution].en_brouillon? }

  Verify.evidence(DOSSIER, page, 'ligne-remise', "focus=#{focus.inspect} brouillon=#{brouillon.inspect}")
end

def erreur_elle_meme(page, ctx)
  onglet_integrees(page, ctx[:solution], 'solutions-integrees')
  Verify.choisir(page, "Brique, logiciel ou portail de #{SOLUTIONS} (obligatoire)", ctx[:solution].libelle_admin)
  raise 'liste de type dans l’onglet Solutions qu’elle intègre' if page.has_field?("Type d’intégration de #{SOLUTIONS} (obligatoire)", wait: 0)

  page.click_button "Ajouter #{SOLUTIONS}"
  erreur = page.find('#erreurs_solutions_integration', text: 'elle-même')
  en_base = compter(ctx[:solution])
  raise "créée malgré l'erreur : #{en_base} au lieu de #{ctx[:avant]}" unless en_base == ctx[:avant]

  preuve_de_l_erreur(page, erreur, en_base, ctx[:avant])
end

def preuve_de_l_erreur(page, erreur, en_base, avant)
  Verify.evidence(DOSSIER, page, 'erreur-ligne', "erreur=#{erreur.text} focus=#{Verify.focus_sur(page)} en_base=#{en_base} avant=#{avant} " \
                                                 "decrit_par=#{page.find('tr#solutions_integration button[id^=enregistrer_]')['aria-describedby']}")
end

def ajouter_une_ligne(page, ligne, choix)
  choix.each { |champ, valeur| Verify.choisir(page, "#{champ} de #{ligne} (obligatoire)", valeur) }
  page.click_button "Ajouter #{ligne}"
  Verify.plus_tard(page)
  page.assert_selector '#message-integrations .fr-valid-text', text: choix.values.first
end

def ajouter_l_integree(page, ctx)
  Verify.onglet(page, 'API et données intégrées')
  ajouter_une_ligne(page, INTEGRE, 'API ou jeu de données' => ctx[:api].libelle_admin)
  page.assert_selector '#message-integrations .fr-valid-text', text: "#{ctx[:api].libelle_admin} (l’utilise) » : #{BROUILLON_ENREGISTRE}"
  ctx[:integree_creee] = integree_creee(ctx)
  page.assert_selector "tr#integration_#{ctx[:integree_creee].id}"
end

def integree_creee(ctx)
  creee = lu { ctx[:solution].integrations_comme_integratrice.find_by!(integree: ctx[:api]) }
  raise "type #{creee.type_integration} au lieu de consomme" unless creee.consomme?

  creee
end

def ajouter_l_integratrice(page, ctx)
  Verify.onglet(page, 'Solutions qui l’intègrent')
  ajouter_une_ligne(page, L_INTEGRENT, 'Solution' => ctx[:integratrice].libelle_admin)
  ctx[:integratrice_creee] = lu { ctx[:solution].integrations_comme_integree.find_by!(integratrice: ctx[:integratrice]) }
  page.assert_selector "tr#integration_#{ctx[:integratrice_creee].id}"
end

def ajouter(page, ctx)
  ajouter_l_integree(page, ctx)
  ajouter_l_integratrice(page, ctx)
  preuve_des_ajouts(page, ctx)
end

def badges_de_la_ligne(page, integration) = page.find("tr#integration_#{integration.id}", visible: :all).all('p.fr-badge', visible: :all).map { it.text(:all).squish }

def preuve_des_ajouts(page, ctx)
  ajoutees = [ctx[:integree_creee], ctx[:integratrice_creee]]
  badges = ajoutees.map { badges_de_la_ligne(page, it) }
  brouillons = lu { ajoutees.map { it.reload.brouillon.to_h.values_at('ajoutee', 'porteuse_id') } }
  raise "badges #{badges}, brouillons #{brouillons}" unless badges == [[AJOUTEE]] * 2 && brouillons == [['1', ctx[:solution].id]] * 2

  vides = [%w[integrees integree], %w[integratrices integratrice]].map { |liste, cote| page.all("tr##{liste}_integration input[name='integration[#{cote}_id]']:checked", visible: :all).map(&:value).join }
  types = ajoutees.map(&:type_integration)
  listes_de_type = %w[api-fournies api-integrees integratrices].map { page.all("#onglet-#{it}-panneau select[name='integration[type_integration]']", visible: :all).size }
  onglets = onglets_a_jour(page, ctx, 1)
  Verify.evidence(DOSSIER, page, 'ajoutees', "en_base=#{compter(ctx[:solution])} avant=#{ctx[:avant]} badges=#{badges} lignes_vides=#{vides.inspect} types=#{types} " \
                                             "listes_de_type_par_onglet=#{listes_de_type} onglets=#{onglets}")
  absentes_de_l_autre_fiche(page, ctx)
end

def absentes_de_l_autre_fiche(page, ctx)
  onglet_integrees(page, ctx[:api], 'integratrices')
  page.assert_no_selector "tr#integration_#{ctx[:integree_creee].id}", visible: :all
  onglet_integrees(page, ctx[:integratrice], 'api-integrees')
  page.assert_no_selector "tr#integration_#{ctx[:integratrice_creee].id}", visible: :all
end

def tableaux_a_l_etroit(page, ctx, onglet)
  page.visit("/admin/solutions/#{ctx[:solution].id}/edit?onglet=#{onglet}")
  page.evaluate_script("[...document.querySelectorAll('#onglet-#{onglet}-panneau .fr-table__content')].map(c => [c.scrollWidth, c.clientWidth])")
end

def mesurer_a(page, ctx, largeur)
  page.current_window.resize_to(largeur, 1024)
  defilement = %w[api-integrees integratrices].flat_map { tableaux_a_l_etroit(page, ctx, it) }
  raise "tableaux à #{largeur} px : #{defilement}" if defilement.empty? || defilement.any? { |defilable, visible| defilable > visible }

  onglet_integrees(page, ctx[:solution])
  selects = page.evaluate_script("[...document.querySelector('tr#integration_#{ctx[:integration].id}').querySelectorAll('[data-choix-filtrable-target=filtre], select')].map(s => s.clientWidth)")
  raise "selects trop étroits à #{largeur} px (solution, statut) : #{selects}" if selects.first < 150 || selects.last < 180

  Verify.evidence(DOSSIER, page, "largeur-#{largeur}", "tableaux_defilable_visible=#{defilement} selects_solution_statut=#{selects}")
end

def largeurs(page, ctx)
  [1280, 1024].each { mesurer_a(page, ctx, it) }
  page.current_window.resize_to(375, 812)
  onglet_integrees(page, ctx[:solution])
  Verify.evidence(DOSSIER, page, 'etroit-375', "defilement_horizontal=#{page.evaluate_script('document.documentElement.scrollWidth > innerWidth')}")
  page.current_window.resize_to(1280, 1024)
end

def refuser_puis_supprimer(page, integration, poubelle, ajoutee)
  attendue = Verify.question_de_suppression("#{poubelle} ?", ajoutee)
  Verify.refuser_la_suppression(page, poubelle, attendue)
  page.assert_selector "tr#integration_#{integration.id}"
  raise 'refuser la confirmation a supprimé' unless lu { Integration.exists?(integration.id) }

  page.accept_confirm(attendue) { page.click_button poubelle }
  page.assert_selector '#message-integrations .fr-valid-text', text: 'supprimé'
  page.assert_no_selector "tr#integration_#{integration.id}"
end

def supprimer_depuis_la_ligne(page, integration)
  refuser_puis_supprimer(page, integration, "Supprimer l’intégration #{integration.libelle}", true)
  focus = page.evaluate_script("document.activeElement.closest('#message-integrations')?.textContent?.trim()")
  raise "focus perdu après suppression (#{Verify.focus_sur(page).inspect})" unless focus&.include?('supprimé')

  focus
end

def defaire(page, ctx)
  fiche_de_l_ajoutee = avertissement_de_la_fiche(page, ctx[:integree_creee], true)
  onglet_integrees(page, ctx[:solution])
  ctx[:focus] = [supprimer_depuis_la_ligne(page, ctx[:integree_creee])]
  Verify.onglet(page, 'Solutions qui l’intègrent')
  ctx[:focus] << supprimer_depuis_la_ligne(page, ctx[:integratrice_creee])
  ctx[:onglets] = onglets_a_jour(page, ctx, 0)
  ctx[:fiche_de_l_ajoutee] = fiche_de_l_ajoutee
  etat_revenu(ctx)
end

def avertissement_de_la_ligne(page, solution, integration, onglet = 'api-integrees')
  onglet_integrees(page, solution, onglet)
  poubelle = "Supprimer l’intégration #{integration.libelle}"
  attendue = "#{poubelle} ?"
  Verify.refuser_la_suppression(page, poubelle, attendue)
  attendue
end

def avertissement_de_la_fiche(page, integration, ajoutee)
  page.visit("/admin/integrations/#{integration.id}/edit")
  Verify.refuser_la_suppression_de_la_fiche(page, ajoutee)
end

def toujours_en_base(*integrations)
  raise 'intégration supprimée par une confirmation refusée' unless lu { Integration.where(id: integrations).count == integrations.size }
end

def lire_les_avertissements(page, ctx)
  {
    ligne_publiee: avertissement_de_la_ligne(page, ctx[:solution], ctx[:integration]),
    fiche_publiee: avertissement_de_la_fiche(page, ctx[:integration], false),
    ligne_masquee: avertissement_de_la_ligne(page, ctx[:masquee], ctx[:integration_masquee]),
    ligne_masquee_api_publiee: avertissement_de_la_ligne(page, ctx[:masquee], ctx[:integration_mixte]),
    ligne_masquee_autre_cote: avertissement_de_la_ligne(page, ctx[:masquee_api], ctx[:integration_masquee], 'integratrices'),
    fiche_masquee: avertissement_de_la_fiche(page, ctx[:integration_masquee], false)
  }
end

def avertissements(page, ctx)
  lu = lire_les_avertissements(page, ctx)
  toujours_en_base(ctx[:integration], ctx[:integration_masquee], ctx[:integration_mixte])
  Verify.evidence(DOSSIER, page, 'avertissement', lu.map { |cle, texte| "#{cle}=#{texte.inspect}" }.join(' '))
end

def modifier_et_supprimer_tout_de_suite(page, ctx)
  integration = ctx[:integration_masquee]
  nom = "l’intégration #{integration.libelle}"
  onglet_integrees(page, ctx[:masquee])
  page.assert_selector '#onglet-api-integrees-panneau p', text: BANDEAU_MASQUEE
  page.select Integration::STATUTS.first, from: "Statut de #{nom}"
  page.click_button "Enregistrer #{nom}"
  page.assert_selector '#message-integrations .fr-valid-text', text: 'enregistré'
  page.assert_no_selector '#message-integrations', text: BROUILLON_ENREGISTRE
  immediat = lu { integration.reload.slice(:statut, :brouillon) }
  raise "statut d’une ligne masquée : #{immediat}" unless immediat == { 'statut' => Integration::STATUTS.first, 'brouillon' => nil }

  page.accept_confirm("Supprimer #{nom} ?") { page.click_button "Supprimer #{nom}" }
  page.assert_selector '#message-integrations .fr-valid-text', text: 'supprimé'
  page.assert_no_selector "tr#integration_#{integration.id}"
  raise 'ligne masquée gardée dans un brouillon' if lu { Integration.exists?(integration.id) }

  Verify.evidence(DOSSIER, page, 'masquee-immediate', "apres_statut=#{immediat} supprimee=true")
end

def retrait_porte_par_la_publiee(page, ctx)
  integration = ctx[:integration_mixte]
  nom = "l’intégration #{integration.libelle}"
  onglet_integrees(page, ctx[:masquee])
  page.accept_confirm("Supprimer #{nom} ?") { page.click_button "Supprimer #{nom}" }
  page.assert_selector '#message-integrations .fr-valid-text', text: BROUILLON_ENREGISTRE
  brouillon = lu { integration.reload.brouillon.to_h }
  raise "porteuse #{brouillon}" unless brouillon.values_at('retiree', 'porteuse_id') == ['1', ctx[:api_publiee].id]

  attente = "En attente dans le brouillon de #{ctx[:api_publiee].libelle_admin}"
  page.assert_selector "tr#integration_#{integration.id}", text: attente
  page.assert_no_selector "tr#integration_#{integration.id} select, tr#integration_#{integration.id} button"
  focus_sur_le_bouton(page, attente)

  onglet_integrees(page, ctx[:api_publiee], 'integratrices')
  page.assert_selector "tr#integration_#{integration.id}.retiree"
  Verify.evidence(DOSSIER, page, 'porteuse-retiree', "brouillon=#{brouillon} sur_la_fiche_publiee=#{badges_de_la_ligne(page, integration)}")
  abandonner_le_brouillon_de(page, ctx[:api_publiee])
  rendue = lu { integration.reload.brouillon.nil? && Integration.exists?(integration.id) }
  raise 'ligne retirée non remise par l’abandon de la solution publiée' unless rendue
end

def ajouter_vers_la_publiee(page, ctx, onglet, ligne, choix)
  onglet_integrees(page, ctx[:masquee], onglet)
  Verify.choisir(page, "#{choix[:champ]} de #{ligne} (obligatoire)", choix[:valeur])
  page.select(choix[:type], from: "Type d’intégration de #{ligne} (obligatoire)") if choix[:type]
  page.click_button "Ajouter #{ligne}"
  page.assert_selector '#message-integrations .fr-valid-text', text: 'en attente dans le brouillon de'
end

def message_d_attente(page, ctx, porteuse)
  message = page.find('#message-integrations .fr-valid-text')
  texte = message.text(:all).squish
  attendu = /\A« .+ » : en attente dans le brouillon de #{Regexp.escape(porteuse.libelle_admin)}, sur sa fiche\.\z/
  raise "message #{texte.inspect}" unless texte.match?(attendu)

  href = message.find_link(porteuse.libelle_admin)[:href]
  raise "lien vers #{href}" unless href.end_with?("/admin/solutions/#{porteuse.id}/edit")

  focus = page.evaluate_script("document.activeElement.closest('#message-integrations') ? 'message' : document.activeElement.outerHTML.slice(0, 100)")
  (ctx[:focus_attente] ||= []) << focus

  texte
end

def ligne_vide_revenue?(page, liste, cote) = page.all("tr##{liste}_integration input[name='integration[#{cote}_id]']:checked", visible: :all).empty?

def ajout_en_attente(page, ctx, onglet, ligne, choix, cote)
  onglet_integrees(page, ctx[:masquee], onglet)
  avant = libelles_des_onglets(page)
  ajouter_vers_la_publiee(page, ctx, onglet, ligne, choix)
  message = message_d_attente(page, ctx, cote[:porteuse])
  integration = lu { cote[:trouvee].call }
  raise 'ligne vide non revenue' unless ligne_vide_revenue?(page, cote[:liste], cote[:vide])
  raise "onglets #{libelles_des_onglets(page)} au lieu de #{avant}" unless libelles_des_onglets(page) == avant

  Verify.evidence(DOSSIER, page, "attente-#{cote[:liste]}", "message=#{message.inspect} focus=#{ctx[:focus_attente].last.inspect} onglets=#{avant}")
  absente_de_la_masquee(page, ctx, onglet, integration, avant)
  integration
end

def absente_de_la_masquee(page, ctx, onglet, integration, avant)
  onglet_integrees(page, ctx[:masquee], onglet)
  page.assert_no_selector "tr#integration_#{integration.id}", visible: :all
  raise "onglets #{libelles_des_onglets(page)} au lieu de #{avant}" unless libelles_des_onglets(page) == avant
end

def ajoutee_sur_la_fiche_de_la_publiee(page, porteuse, integration, onglet)
  onglet_integrees(page, porteuse, onglet)
  badges = badges_de_la_ligne(page, integration)
  brouillon = lu { integration.reload.brouillon.to_h.values_at('ajoutee', 'porteuse_id') }
  raise "badges #{badges}, brouillon #{brouillon}" unless badges == [AJOUTEE] && brouillon == ['1', porteuse.id]

  Verify.evidence(DOSSIER, page, "attente-fiche-de-#{porteuse.id}", "badges=#{badges} brouillon=#{brouillon}")
end

def ajouts_en_attente_chez_la_publiee(page, ctx)
  masquee = ctx[:masquee]
  vers_p = ajout_en_attente(page, ctx, 'solutions-integrees', SOLUTIONS, { champ: 'Brique, logiciel ou portail', valeur: ctx[:publiee].libelle_admin },
                            { porteuse: ctx[:publiee], liste: 'solutions', vide: 'integree', trouvee: -> { masquee.integrations_comme_integratrice.find_by!(integree: ctx[:publiee]) } })
  depuis_r = ajout_en_attente(page, ctx, 'integratrices', L_INTEGRENT, { champ: 'Solution', valeur: ctx[:autre_publiee].libelle_admin },
                              { porteuse: ctx[:autre_publiee], liste: 'integratrices', vide: 'integratrice', trouvee: -> { masquee.integrations_comme_integree.find_by!(integratrice: ctx[:autre_publiee]) } })
  ajoutee_sur_la_fiche_de_la_publiee(page, ctx[:publiee], vers_p, 'integratrices')
  ajoutee_sur_la_fiche_de_la_publiee(page, ctx[:autre_publiee], depuis_r, 'solutions-integrees')
  [ctx[:publiee], ctx[:autre_publiee]].each { abandonner_le_brouillon_de(page, it) }
  reste = lu { Integration.where(id: [vers_p.id, depuis_r.id]).exists? }
  raise 'ligne en attente gardée après l’abandon' if reste
end

def fiche_de_l_integration_retiree(page, ctx)
  integration = ctx[:integration_publiee]
  nom = "l’intégration #{integration.libelle}"
  onglet_integrees(page, ctx[:publiee])
  page.accept_confirm("Supprimer #{nom} ?") { page.click_button "Supprimer #{nom}" }
  page.assert_selector "tr#integration_#{integration.id}.retiree"
  page.visit("/admin/integrations/#{integration.id}/edit")
  etat = page.find(PANNEAU)
  badges = etat.all('.fr-badge', visible: :all).map { it.text(:all).squish }
  attente = "En attente dans le brouillon de #{ctx[:publiee].libelle_admin} : elle se modifie depuis sa fiche."
  raise "état et actions : #{badges} #{etat.text(:all).squish.inspect}" unless badges == [RETIREE] && etat.text(:all).squish.include?(attente)
  raise 'lien vers la fiche absent' unless etat.has_link?(ctx[:publiee].libelle_admin, href: "/admin/solutions/#{ctx[:publiee].id}/edit")

  Verify.evidence(DOSSIER, page, 'page-integration-retiree', "badges=#{badges} attente=#{attente.inspect}")
  refuser_le_statut_de_la_fiche(page, ctx)
end

def refuser_le_statut_de_la_fiche(page, ctx)
  integration = ctx[:integration_publiee]
  page.select Integration::STATUTS.last, from: 'Statut de l’intégration'
  page.click_button 'Enregistrer'
  erreur = "L’intégration attend dans le brouillon de « #{ctx[:publiee].libelle_admin} » : elle se modifie depuis cette fiche"
  page.assert_text erreur
  en_base = lu { integration.reload.slice(:statut, :brouillon) }
  raise "après le refus : #{en_base}" unless en_base['statut'] == Integration::STATUTS.first && en_base['brouillon'].to_h.values_at('retiree', 'porteuse_id') == ['1', ctx[:publiee].id]

  Verify.evidence(DOSSIER, page, 'page-integration-refusee', "erreur=#{erreur.inspect} en_base=#{en_base}")
  abandonner_le_brouillon_de(page, ctx[:publiee])
  raise 'retrait non abandonné' unless lu { integration.reload.brouillon.nil? }
end

def ajouter_a_la_publiee(page, ctx)
  onglet_integrees(page, ctx[:publiee])
  Verify.choisir(page, "API ou jeu de données de #{INTEGRE} (obligatoire)", ctx[:autre].libelle_admin)
  page.select Integration::STATUT_EN_PRODUCTION, from: "Statut de #{INTEGRE}"
  page.click_button "Ajouter #{INTEGRE}"
  Verify.plus_tard(page)
  page.assert_selector '#message-integrations .fr-valid-text', text: BROUILLON_ENREGISTRE
  lu { ctx[:publiee].integrations_comme_integratrice.find_by!(integree: ctx[:autre]) }.tap do |ajoutee|
    page.assert_selector "tr#integration_#{ajoutee.id}", text: /#{AJOUTEE}/i
  end
end

def sur_le_site?(page, ctx) = donnee_publique?(page, ctx[:publiee].reload, ctx[:autre].uid_datagouv)

def publier_la_solution(page, solution)
  onglet_integrees(page, solution)
  page.find(PANNEAU).click_button 'Publier le brouillon'
  page.assert_no_selector "#{PANNEAU} button", text: 'Abandonner le brouillon', wait: REDIRECTION_LENTE
end

def ajoutee_puis_abandonnee(page, ctx)
  ajoutee = ajouter_a_la_publiee(page, ctx)
  en_ligne = sur_le_site?(page, ctx)
  raise 'ligne ajoutée déjà sur le site' if en_ligne

  abandonner_le_brouillon_de(page, ctx[:publiee])
  existe = lu { Integration.exists?(ajoutee.id) }
  raise 'ligne ajoutée gardée après l’abandon' if existe

  Verify.evidence(DOSSIER, page, 'ajoutee-abandonnee', "en_ligne_avant=#{en_ligne} existe_apres=#{existe} en_ligne_apres=#{sur_le_site?(page, ctx)}")
end

def ajoutee_puis_publiee(page, ctx)
  ctx[:ajoutee] = ajouter_a_la_publiee(page, ctx)
  publier_la_solution(page, ctx[:publiee])
  brouillon = lu { ctx[:ajoutee].reload.brouillon }
  en_ligne = sur_le_site?(page, ctx)
  raise "après la publication : brouillon #{brouillon.inspect}, en ligne #{en_ligne}" unless brouillon.nil? && en_ligne

  onglet_integrees(page, ctx[:publiee])
  badges = badges_de_la_ligne(page, ctx[:ajoutee])
  raise "badges #{badges}" unless badges.empty?

  Verify.evidence(DOSSIER, page, 'ajoutee-publiee', "brouillon=#{brouillon.inspect} en_ligne=#{en_ligne}")
end

def retirer_de_la_publiee(page, ctx)
  nom = "l’intégration #{ctx[:ajoutee].libelle}"
  onglet_integrees(page, ctx[:publiee])
  page.accept_confirm("Supprimer #{nom} ?") { page.click_button "Supprimer #{nom}" }
  page.assert_selector "tr#integration_#{ctx[:ajoutee].id}.retiree"
  raise 'donnée retirée du site avant la publication' unless sur_le_site?(page, ctx)
end

def retiree_puis_abandonnee(page, ctx)
  retirer_de_la_publiee(page, ctx)
  abandonner_le_brouillon_de(page, ctx[:publiee])
  onglet_integrees(page, ctx[:publiee])
  page.assert_no_selector "tr#integration_#{ctx[:ajoutee].id}.retiree"
  page.assert_selector "tr#integration_#{ctx[:ajoutee].id} select"
  en_ligne = sur_le_site?(page, ctx)
  raise "retrait abandonné : en ligne #{en_ligne}, base #{lu { ctx[:ajoutee].reload.brouillon.inspect }}" unless en_ligne && lu { ctx[:ajoutee].reload.brouillon.nil? }

  Verify.evidence(DOSSIER, page, 'retrait-abandonne', "brouillon=nil en_ligne=#{en_ligne}")
end

def retiree_puis_publiee(page, ctx)
  retirer_de_la_publiee(page, ctx)
  publier_la_solution(page, ctx[:publiee])
  existe = lu { Integration.exists?(ctx[:ajoutee].id) }
  en_ligne = sur_le_site?(page, ctx)
  raise "après la publication du retrait : base #{existe}, en ligne #{en_ligne}" if existe || en_ligne

  onglet_integrees(page, ctx[:publiee])
  page.assert_no_selector "tr#integration_#{ctx[:ajoutee].id}"
  Verify.evidence(DOSSIER, page, 'retrait-publie', "existe=#{existe} en_ligne=#{en_ligne}")
end

def masquer_la_solution(page, solution)
  onglet_integrees(page, solution)
  page.find(PANNEAU).click_button 'Masquer'
  page.assert_selector "#{PANNEAU} button", exact_text: 'Publier', wait: REDIRECTION_LENTE
end

def changement_confie_au_masquage(page, ctx)
  integration = ctx[:integration_publiee]
  nom = "l’intégration #{integration.libelle}"
  onglet_integrees(page, ctx[:publiee])
  page.select Integration::STATUT_EN_PRODUCTION, from: "Statut de #{nom}"
  page.click_button "Enregistrer #{nom}"
  page.assert_selector '#message-integrations .fr-valid-text', text: BROUILLON_ENREGISTRE
  masquer_la_solution(page, ctx[:publiee])
  brouillon = lu { integration.reload.brouillon.to_h }
  raise "après le masquage de la porteuse : #{brouillon}" unless brouillon.values_at('statut', 'porteuse_id') == [Integration::STATUT_EN_PRODUCTION, ctx[:api_publiee].id]

  onglet_integrees(page, ctx[:api_publiee], 'integratrices')
  manquants = ['Publier le brouillon', 'Abandonner le brouillon'] - boutons_du_panneau(page)
  statut = statut_du_champ(page, nom)
  raise "fiche de l’autre solution : boutons absents #{manquants}, statut #{statut.inspect}" unless manquants.empty? && statut == Integration::STATUT_EN_PRODUCTION

  Verify.evidence(DOSSIER, page, 'masquage-confie', "brouillon=#{brouillon} boutons=#{boutons_du_panneau(page)} statut=#{statut.inspect}")
end

def ecrit_au_masquage_des_deux(page, ctx)
  integration = ctx[:integration_publiee]
  masquer_la_solution(page, ctx[:api_publiee])
  ecrit = lu { integration.reload.slice(:statut, :brouillon) }
  raise "les deux masquées : #{ecrit}" unless ecrit == { 'statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil }

  Verify.evidence(DOSSIER, page, 'masquage-ecrit', "integration=#{ecrit}")
end

def ligne_rendue_a_l_abandon(page, ctx)
  integration = ctx[:integration_publiee]
  nom = "l’intégration #{integration.libelle}"
  autre = lu { Solution.create!(nom: "#{prefixe} R", categorie: 'logiciel_metier_cle_en_main', visible: true) }
  onglet_integrees(page, ctx[:api_publiee], 'integratrices')
  Verify.choisir(page, "Solution de #{nom} (obligatoire)", autre.libelle_admin)
  page.click_button "Enregistrer #{nom}"
  page.assert_selector "tr#integration_#{integration.id}", text: "En attente dans le brouillon de #{autre.libelle_admin}"
  en_base = lu { integration.reload.slice(:integratrice_id, :brouillon) }
  raise "après le changement de côté : #{en_base}" unless en_base['integratrice_id'] == ctx[:publiee].id && en_base['brouillon'].to_h.values_at('integratrice_id', 'porteuse_id', 'ajoutee') == [autre.id.to_s, autre.id, nil]

  onglet_integrees(page, autre)
  page.assert_selector "tr#integration_#{integration.id} p.fr-badge", text: /\A#{AJOUTEE}\z/i
  page.assert_selector "tr#integration_#{integration.id} select"
  Verify.evidence(DOSSIER, page, 'ligne-confiee', "en_base=#{en_base}")
  abandonner_le_brouillon_de(page, autre)
  rendue = lu { Integration.find_by(id: integration.id)&.slice(:integratrice_id, :statut, :brouillon) }
  raise "après l’abandon : #{rendue.inspect}" unless rendue == { 'integratrice_id' => ctx[:publiee].id, 'statut' => Integration::STATUT_EN_PRODUCTION, 'brouillon' => nil }

  onglet_integrees(page, ctx[:api_publiee], 'integratrices')
  page.assert_selector "tr#integration_#{integration.id} select"
  Verify.evidence(DOSSIER, page, 'ligne-rendue', "rendue=#{rendue}")
end

def etat_revenu(ctx)
  en_base = compter(ctx[:solution])
  raise "intégrations #{en_base} au lieu de #{ctx[:avant]}" unless en_base == ctx[:avant]

  statut, brouillon, en_brouillon = lu { [ctx[:integration].reload.statut, ctx[:integration].brouillon, ctx[:solution].en_brouillon?] }
  raise "statut #{statut.inspect} au lieu de #{ctx[:statut].inspect}" unless statut == ctx[:statut]
  raise "brouillon resté : #{brouillon.inspect}, solution en brouillon : #{en_brouillon}" unless brouillon.nil? && !en_brouillon
end

def preuve(page, ctx)
  etat_revenu(ctx)
  Verify.evidence(DOSSIER, page, 'defait', "url=#{page.current_path} en_base=#{compter(ctx[:solution])} avant=#{ctx[:avant]} statut=#{ctx[:statut].inspect} " \
                                           "focus=#{ctx[:focus]} onglets=#{ctx[:onglets]} fiche_de_l_ajoutee=#{ctx[:fiche_de_l_ajoutee].inspect}")
  Verify.logout(page)
end

def nettoyer(ctx)
  lu do
    Solution.where('nom LIKE ?', "#{prefixe} %").destroy_all
    Integration.where(id: [ctx[:integree_creee]&.id, ctx[:integratrice_creee]&.id].compact).destroy_all
    Integration.portees_par(ctx[:solution]).update_all(brouillon: nil)
  end
end

def bouquet_dans_la_liste(page, bouquet)
  Verify.login(page)
  Verify.rubrique(page, 'Solutions')
  Verify.rechercher(page, bouquet.nom)
  page.find("nav[aria-label='Liste des solutions'] a[href^='/admin/solutions/#{bouquet.id}/edit']").click
  page.assert_current_path("/admin/solutions/#{bouquet.id}/edit", ignore_query: true)
  page.assert_selector "nav[aria-label='Liste des solutions'] a[aria-current=page]"
  Verify.evidence(DOSSIER, page, 'bouquet-liste', "bouquet=#{bouquet.id} url=#{URI(page.current_url).request_uri}")
end

def onglet_du_bouquet(page, bouquet)
  page.visit("/admin/solutions/#{bouquet.id}/edit")
  Verify.onglet(page, 'Solutions qui l’intègrent')
  titre = page.find('[role=tab][aria-selected=true]').text
  lignes = bouquet.integrations_de_ses_api.count
  total = bouquet.integrations_comme_integree.count + lignes
  raise "onglet #{titre} != #{total}" unless titre == "Solutions qui l’intègrent (#{total})"

  lignes_via(page, titre, lignes)
end

def lignes_via(page, titre, lignes)
  items = page.all('#onglet-integratrices-panneau ul li', visible: :all)
  raise "lignes via #{items.size} != #{lignes}" unless items.size == lignes && items.all? { it.text(:all).include?(' — via ') }

  page.scroll_to(items.first, align: :center)
  Verify.evidence(DOSSIER, page, 'bouquet-lignes-via', "onglet=#{titre} lignes_via=#{items.size} premiere=#{items.first.text(:all)}")
  items
end

def lien_du_bouquet(page, bouquet, items)
  premiere = items.first.text(:all)
  items.first.click_link 'Voir la fiche'
  page.assert_no_current_path("/admin/solutions/#{bouquet.id}/edit")
  ouverte = Solution.find(page.current_path[%r{/admin/solutions/(\d+)/edit}, 1])
  raise "fiche ouverte #{ouverte.libelle_admin} pas dans #{premiere}" unless bouquet.exposees.include?(ouverte)

  Verify.evidence(DOSSIER, page, 'bouquet-fiche-via', "lignes_via=#{items.size} api_ouverte=#{ouverte.libelle_admin}")
end

def preuve_du_bouquet(page)
  manquantes = %w[bouquet-liste bouquet-lignes-via bouquet-fiche-via].reject { Verify::ROOT.join(DOSSIER, "#{Verify.browser}-#{it}.png").exist? }
  raise "captures manquantes : #{manquantes}" if manquantes.any?

  Verify.logout(page)
end

Verify.drive(__FILE__) do |page|
  ctx = contexte
  ctx[:avant] = compter(ctx[:solution])
  ctx[:nombres] = ctx[:solution].nombres_d_integrations
  solutions_jetables(ctx)
  Verify.login(page)
  Verify.check('Row') { modifier_le_statut(page, ctx) }
  Verify.check('Draft') { solution_en_brouillon(page, ctx) }
  Verify.check('Abandon') { abandonner_le_statut(page, ctx) }
  Verify.check('Retire') { retirer_la_ligne(page, ctx) }
  Verify.check('Remettre') { remettre_la_ligne(page, ctx) }
  Verify.check('Error') { erreur_elle_meme(page, ctx) }
  Verify.check('Add') { ajouter(page, ctx) }
  Verify.check('Width') { largeurs(page, ctx) }
  Verify.check('Undo') { defaire(page, ctx) }
  Verify.check('Warning') { avertissements(page, ctx) }
  Verify.check('Immediate') { modifier_et_supprimer_tout_de_suite(page, ctx) }
  Verify.check('Porteuse') { retrait_porte_par_la_publiee(page, ctx) }
  Verify.check('Pending add') { ajouts_en_attente_chez_la_publiee(page, ctx) }
  Verify.check('Own page') { fiche_de_l_integration_retiree(page, ctx) }
  Verify.check('Added then abandoned') { ajoutee_puis_abandonnee(page, ctx) }
  Verify.check('Publish add') { ajoutee_puis_publiee(page, ctx) }
  Verify.check('Retire then abandon') { retiree_puis_abandonnee(page, ctx) }
  Verify.check('Publish retire') { retiree_puis_publiee(page, ctx) }
  Verify.check('Hand over') { changement_confie_au_masquage(page, ctx) }
  Verify.check('Both masked') { ecrit_au_masquage_des_deux(page, ctx) }
  Verify.check('Repoint') { ligne_rendue_a_l_abandon(page, ctx) }
  Verify.check('Proof') { preuve(page, ctx) }
  bouquet = Solution.all.max_by { it.integrations_de_ses_api.size }
  Verify.check('Bouquet list') { bouquet_dans_la_liste(page, bouquet) }
  items = Verify.check('Bouquet tab') { onglet_du_bouquet(page, bouquet) }
  Verify.check('Bouquet link') { lien_du_bouquet(page, bouquet, items) }
  Verify.check('Bouquet proof') { preuve_du_bouquet(page) }
  Verify.check('Pending focus') { raise "focus après l’ajout : #{ctx[:focus_attente]}" unless ctx[:focus_attente].size == 2 && ctx[:focus_attente].all? { it.include?('id="enregistrer_') } }
ensure
  nettoyer(ctx) if ctx
end
