require_relative '../harness'

DOSSIER = 'admin-liste-filtrable'.freeze
LEGENDE = 'Intégrations'.freeze

API = Integration.group(:integree_id).order(count_all: :desc).count.keys.first

def bouton_des_integrations = "Ajouter / modifier une intégration pour #{Solution.find(API).libelle_admin}"

def preparer(nom)
  demarche = Demarche.create!(nom:)
  Recommandation.create!(demarche:, solution_id: API, niveau: :niveau_2)
  integrations = Integration.consomme.where(integree_id: API).includes(:integratrice, :integree).order(:id).to_a
  demarche.integrations = integrations.first(2)
  [demarche, integrations]
end

def proposees(demarche)
  carte = demarche.recommandations.first
  ActiveRecord::Base.uncached { Demarche.find(demarche.id).integrations_par_carte([carte]).fetch(carte, []) }
end

def champ(groupe) = Verify.champ_de_filtre(groupe)[:id]
def compte(groupe) = groupe.find('[aria-live=polite]').text
def nb_visibles(groupe) = Verify.cases_affichees(groupe).size
def fond(page, groupe) = page.evaluate_script('getComputedStyle(arguments[0]).backgroundColor', groupe.find('[data-liste-filtrable-target=resultats]'))
def referme?(page, groupe, sans_cadre) = nb_visibles(groupe) == 2 && fond(page, groupe) == sans_cadre

def liste_courte(page)
  courte = Integration.order(:id).find { (1..10).cover?(it.demarches_proposees.count) }
  page.visit("/admin/integrations/#{courte.id}/edit")
  proposees = courte.demarches_proposees.count
  visibles = page.find(:fieldset, 'Démarches').all('.fr-checkbox-group label', visible: true).size
  raise "courte liste : #{visibles} cases visibles sur #{proposees}" unless visibles == proposees
  raise 'courte liste : champ de filtre présent' if page.find(:fieldset, 'Démarches').has_css?('[data-liste-filtrable-target=filtre]', wait: 0)

  "intégration #{courte.id} : visibles=#{visibles} proposées=#{proposees} filtre=absent"
end

GROUPES = ['Démarche à destination de :', 'Catégorie de solution', 'Type de simplification'].freeze

def groupes_de_vocabulaires(page, demarche)
  page.visit("/admin/demarches/#{demarche.id}/edit")
  groupes = page.all('#formulaire-fiche fieldset:has(> .fr-fieldset__element input[name="demarche[vocabulaire_ids][]"])')
  categories = groupes.map { it.find('legend', match: :first).text }
  raise "groupes de vocabulaires #{categories}" unless categories == GROUPES

  aides = groupes.sum { Verify.liens_d_aide(it).size }
  proposables = Vocabulaire.proposables.where(categorie: %w[usager solution type_simplification]).count
  raise "#{aides} « ? » pour #{proposables} vocabulaires proposables" unless aides == proposables

  categories
end

def cochees_seules(page, total)
  groupe = Verify.liste_filtrable(Verify.fenetre(page, bouton_des_integrations), LEGENDE)
  coches = Verify.cases_affichees(groupe)
  raise "cases visibles sans filtre #{coches.size}" unless coches.size == 2 && coches.all?(&:checked?)
  raise "compte #{compte(groupe)}" unless compte(groupe) == "2 cochés sur #{total}"

  groupe
end

def tabs_pour_sortir(page, groupe)
  (1..10).find do
    page.send_keys :tab
    !page.evaluate_script("document.activeElement.closest('[data-controller=liste-filtrable]') === arguments[0]", groupe)
  end
end

def traversee_au_clavier(page, groupe)
  page.execute_script("document.querySelector('dialog[open] .fr-btn--close').focus()")
  page.send_keys :tab
  raise 'Tab n’entre pas sur « Seulement en production »' unless Verify.focus_sur(page) == Verify.case_en_production(groupe)[:id]

  page.send_keys :tab
  raise 'Tab n’entre pas dans le filtre' unless Verify.focus_sur(page) == champ(groupe)
  raise 'Tab a ouvert la liste' unless nb_visibles(groupe) == 2

  tabs = tabs_pour_sortir(page, groupe)
  raise "#{tabs} Tab pour traverser la liste" unless tabs == 6

  Verify.evidence(DOSSIER, page, 'traversee-au-clavier', "tabs_du_filtre_a_la_suite=#{tabs} visibles=2")
end

def seulement_en_production(page, groupe, demarche)
  production = Verify.case_en_production(groupe)
  raise 'case « en production » absente ou décochée' unless production&.checked?

  integrations = proposees(demarche)
  attendues = integrations.count { it.id.in?(demarche.integration_ids) || it.statut == Integration::STATUT_EN_PRODUCTION }
  raise 'toutes les intégrations sont en production : rien à prouver' if attendues == integrations.size

  Verify.champ_de_filtre(groupe).click
  raise "en production seulement : #{nb_visibles(groupe)} cases, #{attendues} attendues" unless nb_visibles(groupe) == attendues

  Verify.evidence(DOSSIER, page, 'seulement-en-production', "visibles=#{attendues} total=#{integrations.size}")
  groupe.find("label[for='#{production[:id]}']").click
  raise "case décochée : #{nb_visibles(groupe)} cases sur #{integrations.size}" unless nb_visibles(groupe) == integrations.size

  groupe.click_button 'Effacer le filtre des intégrations'
end

def tous_au_clic(page, groupe, total, sans_cadre)
  Verify.champ_de_filtre(groupe).click
  raise "cases visibles au clic #{nb_visibles(groupe)}" unless nb_visibles(groupe) == total
  raise 'compte changé au clic' unless compte(groupe) == "2 cochés sur #{total}"
  raise "pas de cadre gris (#{fond(page, groupe)})" if fond(page, groupe) == sans_cadre

  Verify.evidence(DOSSIER, page, 'tous-au-clic-encadres', "visibles=#{nb_visibles(groupe)} total=#{total} fond=#{fond(page, groupe)} fond_ferme=#{sans_cadre}")
end

def croix(page, groupe, sans_cadre)
  Verify.filtrer(groupe, 'zzz')
  groupe.click_button 'Effacer le filtre des intégrations'
  raise 'croix : filtre non vide' unless Verify.champ_de_filtre(groupe).value == ''
  raise "croix : #{nb_visibles(groupe)} cases" unless referme?(page, groupe, sans_cadre)
  raise 'croix : focus perdu' unless Verify.focus_sur(page) == champ(groupe)

  Verify.evidence(DOSSIER, page, 'croix-referme', "visibles=#{nb_visibles(groupe)} fond=#{fond(page, groupe)}")
end

def fleche_bas_puis_sortie(page, groupe, total, sans_cadre)
  page.send_keys :down
  raise 'flèche bas n’ouvre pas' unless nb_visibles(groupe) == total

  2.times { page.send_keys %i[shift tab] }
  raise "sortie : #{nb_visibles(groupe)} cases" unless referme?(page, groupe, sans_cadre)

  Verify.evidence(DOSSIER, page, 'fleche-bas-puis-sortie-referme', "visibles=#{nb_visibles(groupe)}")
end

def sans_accent(texte) = I18n.transliterate(texte).downcase

def editeur_absent_du_libelle(integrations)
  integrations.each do |integration|
    next if sans_accent(integration.integree.libelle_admin).include?(sans_accent(integration.integratrice.nom))

    editeur = integration.noms_des_editeurs.find { !sans_accent(integration.libelle).include?(sans_accent(it)) }
    return [integration, editeur] if editeur
  end
  raise 'aucune intégration dont l’éditeur manque au libellé'
end

def montree_pour(groupe, saisie, cible)
  Verify.filtrer(groupe, saisie)
  groupe.find('label', text: cible.libelle.squish, exact_text: true)
  "#{saisie} → #{nb_visibles(groupe)} affichée(s)"
end

def par_l_editeur(page, groupe, integrations)
  cible, editeur = editeur_absent_du_libelle(integrations)
  par_logiciel = montree_pour(groupe, cible.integratrice.nom, cible)
  par_editeur = montree_pour(groupe, editeur, cible)
  Verify.evidence(DOSSIER, page, 'trouvee-par-l-editeur', "cible=#{cible.id} #{par_editeur} ; #{par_logiciel}")
  groupe.click_button 'Effacer le filtre des intégrations'
end

def atteindre_au_clavier(page, id)
  20.times do
    break if Verify.focus_sur(page) == id

    page.send_keys :tab
  end
  raise 'case cible jamais atteinte au clavier' unless Verify.focus_sur(page) == id
end

def saisir_le_libelle(page, groupe, cible)
  saisie = I18n.transliterate(cible.libelle).upcase.scan(/[[:alnum:]]+/).join(' ')
  Verify.filtrer(groupe, saisie)
  groupe.find('label', text: cible.libelle.squish, exact_text: true)
  page.send_keys :enter
  raise 'Entrée a envoyé le formulaire' if page.has_text?('enregistré', wait: 1)

  saisie
end

def filtrer_et_cocher(page, groupe, cible)
  saisie = saisir_le_libelle(page, groupe, cible)
  atteindre_au_clavier(page, "demarche_integration_ids_#{cible.id}")
  page.send_keys :space
  raise "compte #{compte(groupe)}" unless compte(groupe).include?('3 cochés')

  Verify.evidence(DOSSIER, page, 'filtre-et-coche-au-clavier', "saisie=#{saisie} compte=#{compte(groupe)}")
end

def cible_reste_affichee(groupe, cible)
  Verify.filtrer(groupe, '')
  cochees = Verify.cases_affichees(groupe).select(&:checked?).pluck(:id)
  raise 'cible cachée après effacement' unless cochees.include?("demarche_integration_ids_#{cible.id}")
end

def integrations_en_base(demarche) = ActiveRecord::Base.uncached { Demarche.find(demarche.id).integration_ids.sort }

def enregistrer(page, groupe, demarche, cible)
  cible_reste_affichee(groupe, cible)
  page.find('dialog[open]').click_button 'Enregistrer'
  page.assert_text "« #{demarche.nom} » enregistré."
  page.assert_no_selector 'dialog[open]'
  en_base = integrations_en_base(demarche)
  raise "en base #{en_base}, cible #{cible.id}" unless en_base.size == 3 && en_base.include?(cible.id)

  Verify.evidence(DOSSIER, page, 'enregistre', "en_base=#{en_base} cible=#{cible.id}")
end

def partir(page)
  Verify.filtrer(Verify.liste_filtrable(Verify.fenetre(page, bouton_des_integrations), LEGENDE), 'texte sans nom')
  page.assert_selector '#formulaire-fiche[data-formulaire-modifie-modifie-value=false]'
  page.find('dialog[open]').click_button 'Annuler'
  page.assert_no_selector 'dialog[open]'
  page.find('.fr-breadcrumb').click_link 'Démarches'
  page.assert_selector 'h1', text: 'Démarches'
  Verify.evidence(DOSSIER, page, 'filtre-ignore-en-partant', 'confirmation=aucune')
end

QUITTER = 'Quitter sans enregistrer les modifications ?'.freeze

def ouvrir_les_organisations(page, solution)
  page.visit("/admin/solutions/#{solution.id}/edit")
  groupe = Verify.liste_filtrable(page, 'Organisations')
  Verify.champ_de_filtre(groupe).click
  groupe
end

def nb_cases(groupe) = groupe.all('[data-liste-filtrable-target=element]', visible: :all).size
def anneau_de_focus?(page, groupe) = page.evaluate_script('getComputedStyle(arguments[0]).outlineStyle', groupe) != 'none'

def restee_ouverte(page, groupe, clic)
  visibles = nb_visibles(groupe)
  raise "#{clic} : #{visibles} cases sur #{nb_cases(groupe)}" unless visibles == nb_cases(groupe)
  raise "#{clic} : anneau de focus autour de la liste" if anneau_de_focus?(page, groupe)

  "visibles=#{visibles} total=#{nb_cases(groupe)}"
end

def clic_sur_un_libelle(page, solution)
  groupe = ouvrir_les_organisations(page, solution)
  cible = Organisation.order(:nom).where.not(id: solution.organisation_ids).first
  groupe.find("label[for=solution_organisation_ids_#{cible.id}]").click
  lecture = restee_ouverte(page, groupe, 'clic sur un libellé')
  raise 'clic sur un libellé : case non cochée' unless groupe.find("#solution_organisation_ids_#{cible.id}", visible: :all).checked?

  Verify.evidence(DOSSIER, page, 'clic-sur-un-libelle-dans-un-onglet', "#{lecture} cible=#{cible.id} cochee=true")
  groupe
end

def clic_dans_le_vide(page, groupe)
  groupe.find('[aria-live=polite]').click
  lecture = restee_ouverte(page, groupe, 'clic dans la liste')

  Verify.evidence(DOSSIER, page, 'clic-dans-le-vide-de-la-liste', lecture)
  page.accept_confirm(QUITTER) { page.find('.fr-breadcrumb').click_link 'Solutions' }
  page.assert_text 'Choisissez une solution dans la liste'
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  demarche, integrations = preparer(nom)
  total = proposees(demarche).size
  Verify.login(page)
  Verify.check('Short list') { Verify.evidence(DOSSIER, page, 'courte-liste-entiere', liste_courte(page)) }
  categories = Verify.check('Groups') { groupes_de_vocabulaires(page, demarche) }
  groupe = Verify.check('Checked only') do
    cochees_seules(page, total).tap do |filtre|
      Verify.evidence(DOSSIER, page, 'cochees-seules', "visibles=2 compte=#{compte(filtre)} en_base=#{demarche.integration_ids.size} vocabulaires=#{categories.join(' | ')}")
    end
  end
  Verify.check('Tab passes through') { traversee_au_clavier(page, groupe) }
  Verify.check('Production only') { seulement_en_production(page, groupe, demarche) }
  sans_cadre = fond(page, groupe)
  Verify.check('Click shows all, framed') { tous_au_clic(page, groupe, total, sans_cadre) }
  Verify.check('Cross') { croix(page, groupe, sans_cadre) }
  Verify.check('ArrowDown, then leave') { fleche_bas_puis_sortie(page, groupe, total, sans_cadre) }
  Verify.check('Editor or software') { par_l_editeur(page, groupe, integrations) }
  Verify.check('Filter and keyboard') { filtrer_et_cocher(page, groupe, integrations.last) }
  Verify.check('Save') { enregistrer(page, groupe, demarche, integrations.last) }
  Verify.check('Leave') { partir(page) }
  solution = Solution.joins(:organisations).distinct.order(:id).first
  organisations = Verify.check('Click a label in a tab') { clic_sur_un_libelle(page, solution) }
  Verify.check('Click inside the list') { clic_dans_le_vide(page, organisations) }
  Verify.check('Proof') { Verify.logout(page) }
ensure
  Demarche.where(nom:).destroy_all
end
