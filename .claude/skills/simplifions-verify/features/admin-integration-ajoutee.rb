require_relative '../harness'

DOSSIER = 'admin-integration-ajoutee'.freeze
INTEGRE = 'la nouvelle ligne de « API et données intégrées »'.freeze
TITRE = 'Cocher l’intégration dans les démarches'.freeze

def lu(&) = ActiveRecord::Base.uncached(&)
def integrations(ctx) = lu { Integration.where(integratrice: ctx[:solution], integree: ctx[:api]).to_a }

def preparer(nom)
  solution = Solution.create!(nom:, categorie: 'logiciel_metier_cle_en_main')
  api, autre_api = ["#{nom} api", "#{nom} autre api"].map { Solution.create!(nom: it, categorie: 'api') }
  ou_elle_figure, autre = ["#{nom} où elle figure", "#{nom} autre"].map { Demarche.create!(nom: it) }
  [[ou_elle_figure, api], [autre, api], [ou_elle_figure, autre_api]].each { |demarche, cible| Recommandation.create!(demarche:, solution: cible, niveau: :niveau_2) }
  Integration.create!(integratrice: solution, integree: autre_api, type_integration: 'consomme', demarches: [ou_elle_figure])
  { solution:, api:, autre_api:, ou_elle_figure:, autre: }
end

def ajouter_l_api(page, ctx)
  page.visit("/admin/solutions/#{ctx[:solution].id}/edit")
  Verify.onglet(page, 'API et données intégrées')
  page.select ctx[:api].libelle_admin, from: "API ou jeu de données de #{INTEGRE} (obligatoire)"
  page.click_button "Ajouter #{INTEGRE}"
end

def cases(dialog) = dialog.all('.fr-checkbox-group').map { [it.find('label').text(:all).squish, it.find('input', visible: :all).checked?] }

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
  raise 'Enregistrer de la ligne actif sans changement' unless ligne_ajoutee(page, ctx).has_css?('button[id^=enregistrer_][aria-disabled=true]')

  Verify.evidence(DOSSIER, page, 'demarches-cochees', "demarche_ids=#{demarches}")
end

def doublon_refuse(page, ctx)
  ajouter_l_api(page, ctx)
  ligne = page.find('tr', text: 'Déjà dans la liste')
  raise 'liste de la ligne sans état d’erreur' unless ligne.has_css?('.fr-select-group--error select', visible: :all)
  raise 'fenêtre ouverte malgré le refus' if page.has_css?('dialog[open]', wait: 1)

  nombre = integrations(ctx).size
  raise "#{nombre} intégrations en base" unless nombre == 1

  Verify.evidence(DOSSIER, page, 'doublon-refuse', "erreur=#{ligne.find('.fr-error-text').text} en_base=#{nombre}")
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  ctx = preparer(nom)
  Verify.login(page)
  dialog = Verify.check('Window') { fenetre(page, ctx) }
  dialog = Verify.check('Later, then reopen') { plus_tard_puis_rouvrir(page, ctx, dialog) }
  Verify.check('Check and save') { cocher_et_enregistrer(page, ctx, dialog) }
  Verify.check('Duplicate refused') { doublon_refuse(page, ctx) }
  Verify.check('Proof') { Verify.logout(page) }
ensure
  Demarche.where('nom LIKE ?', "#{nom}%").destroy_all
  Solution.where('nom LIKE ?', "#{nom}%").destroy_all
end
