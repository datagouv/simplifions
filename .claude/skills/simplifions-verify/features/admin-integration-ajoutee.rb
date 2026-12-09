require_relative '../harness'

DOSSIER = 'admin-integration-ajoutee'.freeze
INTEGRE = 'la nouvelle ligne de « API et données intégrées »'.freeze
TITRE = 'Cocher l’intégration dans les démarches'.freeze

def lu(&) = ActiveRecord::Base.uncached(&)
def integrations(ctx) = lu { Integration.where(integratrice: ctx[:solution], integree: ctx[:api]).to_a }

def preparer(nom)
  solution = Solution.create!(nom:, categorie: 'logiciel_metier_cle_en_main')
  api, autre_api = ["#{nom} api", "#{nom} autre api"].map { Solution.create!(nom: it, categorie: 'api', datagouv_organisation: "#{nom} fournisseur") }
  ou_elle_figure, autre = ["#{nom} où elle figure", "#{nom} autre"].map { Demarche.create!(nom: it) }
  [[ou_elle_figure, api], [autre, api], [ou_elle_figure, autre_api]].each { |demarche, cible| Recommandation.create!(demarche:, solution: cible, niveau: :niveau_2) }
  Integration.create!(integratrice: solution, integree: autre_api, type_integration: 'consomme', demarches: [ou_elle_figure])
  Integration.create!(integratrice: solution, integree: Solution.create!(nom: "#{nom} d'espace  api ", categorie: 'api'), type_integration: 'consomme')
  { solution:, api:, autre_api:, ou_elle_figure:, autre: }
end

def ajouter_l_api(page, ctx)
  page.visit("/admin/solutions/#{ctx[:solution].id}/edit")
  Verify.onglet(page, 'API et données intégrées')
  Verify.choisir(page, "API ou jeu de données de #{INTEGRE} (obligatoire)", ctx[:api].libelle_admin)
  page.click_button "Ajouter #{INTEGRE}"
end

def cases(dialog) = dialog.all('.fr-checkbox-group').map { [it.find('label').text(:all).squish, it.find('input', visible: :all).checked?] }

def aucune_liste_ouverte(page, moment)
  ouvertes = page.all('.liste-deroulante', visible: true).size
  raise "#{ouvertes} liste(s) ouverte(s) #{moment}" unless ouvertes.zero?
end

def listes_fermees(page, ctx)
  page.visit("/admin/solutions/#{ctx[:solution].id}/edit")
  2.times do |passage|
    %w[API/jeu\ de\ données\ fournis API\ et\ données\ intégrées].each do |onglet|
      Verify.onglet(page, onglet)
      aucune_liste_ouverte(page, "en arrivant sur « #{onglet} »#{' après rechargement' if passage == 1}")
    end
    page.refresh
  end
  Verify.evidence(DOSSIER, page, 'listes-fermees', 'listes_ouvertes=0 au chargement et après rechargement')
end

def proposition_avec_le_fournisseur(page, ctx)
  page.visit("/admin/solutions/#{ctx[:solution].id}/edit")
  Verify.onglet(page, 'API et données intégrées')
  groupe = page.find(:fieldset, "API ou jeu de données de #{INTEGRE} (obligatoire)", visible: :all)
  hauteur = -> { page.evaluate_script("document.querySelector('tr#integrees_integration button[id^=enregistrer_]').getBoundingClientRect().top + window.scrollY") }
  avant = hauteur.call
  Verify.filtrer(groupe, ctx[:api].datagouv_organisation)
  raise "la liste ouverte décale la ligne (#{avant} puis #{hauteur.call})" unless hauteur.call == avant
  affichees = groupe.all('[data-choix-filtrable-target=element]:not(.fr-hidden) label').map { it.text(:all).squish }
  raise "filtre sur le fournisseur : #{affichees}" unless affichees.include?(ctx[:api].libelle_admin) && affichees.include?(ctx[:autre_api].libelle_admin)

  groupe.all('label').find { it.text(:all).squish == ctx[:api].libelle_admin }.click
  coche = page.find("tr#integrees_integration input[name='integration[integree_id]']:checked", visible: :all).value
  raise "choix coché #{coche.inspect}" unless coche == ctx[:api].id.to_s

  saisie = groupe.find('[data-choix-filtrable-target=filtre]').value
  raise "champ après le choix #{saisie.inspect}, liste ouverte" unless saisie == ctx[:api].libelle_admin && groupe.has_no_css?('[data-liste-filtrable-target=element]:not(.fr-hidden) label', wait: 2)

  statut = page.find_field("Statut de #{INTEGRE}").value
  raise "statut pré-rempli #{statut.inspect}" unless statut == Integration::STATUT_EN_PRODUCTION

  Verify.evidence(DOSSIER, page, 'proposition-avec-le-fournisseur', "filtre=#{ctx[:api].datagouv_organisation} affichees=#{affichees.size} coche=#{coche}")
end

def fenetre(page, ctx)
  ajouter_l_api(page, ctx)
  dialog = page.find('dialog[open]', text: TITRE)
  lues = cases(dialog)
  attendues = [["#{ctx[:ou_elle_figure].nom} Solution déjà référencée ici", false], [ctx[:autre].nom, false]]
  raise "cases #{lues}" unless lues == attendues

  Verify.evidence(DOSSIER, page, 'fenetre', "cases=#{lues}")
  dialog
end

def ligne_ajoutee(page, ctx) = page.find("tr#integration_#{integrations(ctx).sole.id}")

def plus_tard_puis_rouvrir(page, ctx, dialog)
  dialog.click_button 'Plus tard'
  page.assert_no_selector 'dialog[open]'
  bouton = ligne_ajoutee(page, ctx).find('a', text: 'Ajouter aux démarches')
  Verify.evidence(DOSSIER, page, 'bouton-de-la-ligne', "bouton=#{bouton.text}")
  bouton.click
  rouverte = page.find('dialog[open]', text: TITRE)
  raise "cases à la réouverture #{cases(rouverte)}" unless cases(rouverte).none?(&:last) && cases(rouverte).size == 2

  rouverte
end

def cocher_et_enregistrer(page, ctx, dialog)
  dialog.find('label', text: ctx[:autre].nom).click
  dialog.click_button 'Ajouter ces intégrations aux démarches sélectionnées'
  page.assert_no_selector 'dialog[open]'
  page.assert_selector '#message-integrations .fr-valid-text', text: 'enregistré'
  page.assert_current_path("/admin/solutions/#{ctx[:solution].id}/edit", ignore_query: true)
  attendues = [ctx[:autre].id]
  demarches = nil
  20.times { break if (demarches = lu { integrations(ctx).sole.demarche_ids.sort }) == attendues || !sleep(0.25) }
  raise "démarches en base #{demarches}" unless demarches == attendues
  ligne_ajoutee(page, ctx).find('a', text: 'Démarches (1)')
  aucune_liste_ouverte(page, 'après la mise à jour de la ligne')
  raise 'Enregistrer de la ligne actif sans changement' unless ligne_ajoutee(page, ctx).has_css?('button[id^=enregistrer_][aria-disabled=true]')

  Verify.evidence(DOSSIER, page, 'demarches-cochees', "demarche_ids=#{demarches}")
end

def preparer_la_brique(nom, ctx)
  brique = Solution.create!(nom: "#{nom} brique", categorie: 'brique_logicielle', organisations: [Organisation.create!(nom: "#{nom} éditeur", public_ou_prive: 'Public')])
  Integration.create!(integratrice: brique, integree: ctx[:api], type_integration: 'expose')
  ctx[:pour_la_brique] = Demarche.create!(nom: "#{nom} pour la brique")
  Recommandation.create!(demarche: ctx[:pour_la_brique], solution: brique, niveau: :niveau_2)
  brique
end

def donnee_utile_au_brouillon(page, ctx)
  brique = preparer_la_brique(ctx[:solution].nom, ctx)
  page.visit("/admin/solutions/#{brique.id}/edit")
  Verify.onglet(page, 'API/jeu de données fournis')
  page.find("tr#integration_#{Integration.find_by!(integratrice: brique).id}").click_link 'Ajouter aux démarches'
  dialog = page.find('dialog[open]', text: 'Cocher les démarches pour lesquelles ces API et jeux de données sont fournis')
  dialog.assert_text 'attend « Publier le brouillon » sur la démarche'
  dialog.find('label', text: ctx[:pour_la_brique].nom).click
  dialog.click_button 'Enregistrer les données utiles'
  page.find('aside.admin-panneau #message-de-l-etat', text: "Données utiles au brouillon de : #{ctx[:pour_la_brique].nom}")
  utile = lu { Recommandation.find_by(demarche: ctx[:pour_la_brique], solution: ctx[:api]) }
  raise "donnée utile en base #{utile&.attributes.inspect}" unless utile&.niveau_1? && utile.ajoutee_au_brouillon?

  Verify.evidence(DOSSIER, page, 'donnee-utile-au-brouillon', "niveau=#{utile.niveau} brouillon=#{utile.brouillon}")
end

def retirer_la_fournie(page, fournie)
  poubelle = "Supprimer l’intégration #{fournie.libelle}"
  page.accept_confirm("#{poubelle} ?") { page.click_button poubelle }
end

def api_fournie_retiree(page, ctx)
  brique = lu { Solution.find_by!(nom: "#{ctx[:solution].nom} brique") }
  brique.update!(visible: true, slug: "verif-brique-#{Verify.browser}")
  fournie = Integration.find_by!(integratrice: brique, integree: ctx[:api])
  restantes = %w[bis ter].map { Integration.create!(integratrice: brique, integree: Solution.create!(nom: "#{ctx[:solution].nom} api #{it}", categorie: 'api'), type_integration: 'expose') }
  page.visit("/admin/solutions/#{brique.id}/edit")
  Verify.onglet(page, 'API/jeu de données fournis')
  retirer_la_fournie(page, fournie)
  ligne = "tr#integration_#{fournie.id}"
  annonce = "Quand cette fiche sera publiée, cette API sera retirée des données utiles de : #{ctx[:pour_la_brique].nom}."
  page.find("#{ligne} .fr-alert--info", text: annonce)
  raise 'donnée utile supprimée avant la publication' unless lu { Recommandation.exists?(demarche: ctx[:pour_la_brique], solution: ctx[:api]) }
  raise '« Remettre » encore affiché' if page.find(ligne).has_button?('Remettre', wait: 0)

  Verify.evidence(DOSSIER, page, 'retrait-annonce', annonce)
  page.find(ligne).click_button "Annuler le retrait de l’intégration #{fournie.libelle}"
  page.assert_no_selector "#{ligne}.retiree"
  page.assert_no_selector "#{ligne} .fr-alert--info"
  Verify.evidence(DOSSIER, page, 'retrait-annule', "brouillon=#{lu { fournie.reload.brouillon }}")

  retirer_la_fournie(page, fournie)
  page.find("#{ligne} .fr-alert--info", text: annonce)
  page.find('aside.admin-panneau').click_button 'Publier le brouillon'
  publie = "Démarches modifiées et publiées : #{ctx[:pour_la_brique].nom} — « #{ctx[:api].nom} » retirée de leurs données utiles."
  page.find('aside.admin-panneau #message-de-l-etat', text: publie)
  raise 'donnée utile restée après la publication' if lu { Recommandation.exists?(demarche: ctx[:pour_la_brique], solution: ctx[:api]) }
  vides = restantes.reject { page.find("#integration_#{it.id}_integration_integree_id_filtre", visible: :all).value == "#{it.integree.nom} (API)" }
  raise "champs vides après la publication : #{vides.map { it.integree.nom }}" if vides.any?

  Verify.evidence(DOSSIER, page, 'retrait-publie', publie)
end

def doublon_refuse(page, ctx)
  ajouter_l_api(page, ctx)
  ligne = page.find('tr', text: 'Déjà dans la liste')
  raise 'liste de la ligne sans état d’erreur' unless ligne.has_css?('fieldset.fr-fieldset--error')
  raise 'fenêtre ouverte malgré le refus' if page.has_css?('dialog[open]', wait: 1)

  nombre = integrations(ctx).size
  raise "#{nombre} intégrations en base" unless nombre == 1

  Verify.evidence(DOSSIER, page, 'doublon-refuse', "erreur=#{ligne.find('.fr-error-text').text} en_base=#{nombre}")
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  ctx = preparer(nom)
  Verify.login(page)
  Verify.check('Lists closed') { listes_fermees(page, ctx) }
  Verify.check('Provider in the choices') { proposition_avec_le_fournisseur(page, ctx) }
  dialog = Verify.check('Window') { fenetre(page, ctx) }
  dialog = Verify.check('Later, then reopen') { plus_tard_puis_rouvrir(page, ctx, dialog) }
  Verify.check('Check and save') { cocher_et_enregistrer(page, ctx, dialog) }
  Verify.check('Duplicate refused') { doublon_refuse(page, ctx) }
  Verify.check('Provided API useful') { donnee_utile_au_brouillon(page, ctx) }
  Verify.check('Provided API removed') { api_fournie_retiree(page, ctx) }
  Verify.check('Proof') { Verify.logout(page) }
ensure
  Demarche.where('nom LIKE ?', "#{nom}%").destroy_all
  Solution.where('nom LIKE ?', "#{nom}%").destroy_all
  Organisation.where('nom LIKE ?', "#{nom}%").destroy_all
end
