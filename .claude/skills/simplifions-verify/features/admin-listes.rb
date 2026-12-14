require_relative '../harness'

DOSSIER = 'admin-listes'.freeze
ENTETES_INTEGRATIONS = ['Id', 'Solution', 'API ou jeu de données', 'Type d’intégration', 'Statut de l’intégration'].freeze

def lignes_affichees(page) = page.all('tbody tr').map { |ligne| ligne.all('td').map(&:text) }
def entetes(page) = page.all('thead th').map(&:text)

LISTE = "nav[aria-label='Liste des %s']".freeze

def noms_de_la_liste(page, des) = page.all("#{format(LISTE, des)} li a").map { it.find('.fr-text--bold').text }
def comptage(page) = page.find("#{format(LISTE, 'solutions')} [role=status]").text

def solutions_a_gauche(page)
  Verify.rubrique(page, 'Solutions')
  page.assert_selector format(LISTE, 'solutions')
  page.assert_text 'Choisissez une solution dans la liste'
  raise 'tableau ou pagination' if page.has_css?('table, .fr-pagination', wait: 0)

  lignes = noms_de_la_liste(page, 'solutions').size
  raise "lignes #{lignes} != #{Solution.count}" unless lignes == Solution.count && comptage(page) == "#{Solution.count} solutions"

  Verify.evidence(DOSSIER, page, 'solutions-liste', "solutions=#{Solution.count} lignes=#{lignes} comptage=#{comptage(page)}")
end

def recherche(page, integree)
  Verify.rechercher(page, integree.nom)
  noms = noms_de_la_liste(page, 'solutions')
  attendus = Solution.recherche(integree.nom).order(:nom).map(&:nom)
  raise "recherche #{noms} != #{attendus}" unless noms.sort == attendus.sort

  Verify.evidence(DOSSIER, page, 'solutions-recherche', "q=#{integree.nom} lignes=#{noms.size} en_base=#{attendus.size}")
end

def filtres_replies(page)
  page.visit('/admin/demarches')
  bouton = page.find('button[aria-controls=filtres-de-la-liste]')
  raise "bouton #{bouton.text} #{bouton['aria-expanded']}" unless bouton.text == 'Filtres' && bouton['aria-expanded'] == 'false' && page.has_no_field?('État', wait: 0)

  Verify.evidence(DOSSIER, page, 'filtres-replies', "bouton=#{bouton.text} ouvert=#{bouton['aria-expanded']}")
end

def filtre_actif_ouvert(page)
  bouton = page.find('button[aria-controls=filtres-de-la-liste]')
  raise "bouton #{bouton.text} #{bouton['aria-expanded']}" unless bouton.text == 'Filtres (1)' && bouton['aria-expanded'] == 'true' && page.has_field?('État', visible: true)
end

def liste_gardee_sur_la_fiche(page)
  page.visit('/admin/demarches')
  Verify.ouvrir_les_filtres_et_choisir(page, 'Publiées')
  page.assert_current_path(/etat=publiees/, url: true)
  attendu = Demarche.where(visible: true).order(:id).first
  nom = attendu.nom
  Verify.ouvrir_depuis_la_liste(page, nom)
  page.assert_current_path(%r{/admin/demarches/\d+/edit\?.*etat=publiees}, url: true, wait: 15)
  filtre_actif_ouvert(page)
  verifier_fiche_et_liste(page, nom)
  nom
end

def verifier_fiche_et_liste(page, nom)
  page.assert_selector 'h1', text: nom
  page.assert_no_text 'Choisissez une démarche dans la liste'
  ouverte = page.all("#{format(LISTE, 'démarches')} a[aria-current=page]")
  raise "aria-current #{ouverte.size}" unless ouverte.size == 1 && ouverte.first.text.include?(nom)

  etat = page.find_field('État').value
  raise "état #{etat}" unless etat == 'publiees' && page.find("#{format(LISTE, 'démarches')} [role=status]").text.match?(/\A\d+ démarches?\z/)

  Verify.evidence(DOSSIER, page, 'fiche-liste-gardee', "url=#{URI(page.current_url).request_uri} ouverte=#{ouverte.first.text.squish} etat=#{etat}")
end

def invite_et_liste(page)
  Verify.rubrique(page, 'Démarches')
  page.assert_selector format(LISTE, 'démarches')
  page.assert_text 'Choisissez une démarche dans la liste'
  lignes = noms_de_la_liste(page, 'démarches').size
  raise "lignes #{lignes}" unless lignes == Demarche.count && page.has_no_css?('table', wait: 0)

  Verify.evidence(DOSSIER, page, 'demarches-liste', "lignes=#{lignes} en_base=#{Demarche.count}")
end

def recherche_croisee(reco) = "#{reco.demarche.nom.split.first} #{reco.solution.nom.split.last}"

def recherche_jointe(page)
  page.visit('/admin/recommandations')
  reco = Recommandation.includes(:demarche, :solution).order(:id).first
  Verify.rechercher(page, recherche_croisee(reco))
  page.assert_selector 'tbody a', text: reco.libelle
  Verify.evidence(DOSSIER, page, 'recommandations-recherche', "q=#{page.find_field('Rechercher').value} #{lignes_et_visibilite(page)}")
end

def lignes_et_visibilite(page)
  visibles = page.all('tbody tr').map { |ligne| ligne.all('td')[2].text }.tally
  "lignes=#{lignes_affichees(page).size} visible=#{visibles}"
end

def une_seule_page(page)
  raise 'pagination organisations' if page.has_css?('.fr-pagination', wait: 0)

  lignes = lignes_affichees(page).size
  raise "organisations #{lignes} != #{Organisation.count}" unless lignes == Organisation.count

  lignes
end

def organisations(page)
  Verify.rubrique(page, 'Organisations')
  lignes = une_seule_page(page)
  organisation = Organisation.where.not(nom_long: [nil, '']).order(:id).first
  page.assert_selector 'tbody tr', text: "#{organisation.nom} #{organisation.nom_long}"
  Verify.evidence(DOSSIER, page, 'organisations-une-page', "lignes=#{lignes} en_base=#{Organisation.count} nom_long=#{organisation.nom_long}")
end

def ligne_attendue(integration)
  [integration.id.to_s, integration.integratrice.libelle_admin, integration.integree.libelle_admin, integration.type_libelle, integration.statut.to_s]
end

def integrations(page)
  page.visit('/admin/integrations')
  attendu = ligne_attendue(Integration.includes(:integratrice, :integree).order(:id).first)
  raise "entetes #{entetes(page)}" unless entetes(page) == ENTETES_INTEGRATIONS

  premiere = lignes_affichees(page).first
  raise "intégration #{premiere} != #{attendu}" unless premiere == attendu

  Verify.evidence(DOSSIER, page, 'integrations-colonnes', "premiere=#{attendu.join(' | ')}")
end

def ligne_avec_icone(page, demarche)
  gras = page.find("#{format(LISTE, 'démarches')} li a", text: demarche.nom).find('.fr-text--bold')
  icone_masquee = gras.has_css?('[aria-hidden=true]', text: demarche.icone)
  raise "icône #{gras.text}" unless gras.text == "#{demarche.icone} #{demarche.nom}" && icone_masquee

  gras.text
end

def demarches(page)
  Verify.rubrique(page, 'Démarches')
  demarche = Demarche.where.not(icone: [nil, '']).order(:id).first
  Verify.rechercher(page, demarche.nom)
  Verify.evidence(DOSSIER, page, 'demarche-icone', "demarche=#{demarche.id} ligne=#{ligne_avec_icone(page, demarche)}")
end

USAGERS = %w[Associations Entreprises Particuliers].freeze

def cocher_associations_et_entreprises(page)
  Verify.rubrique(page, 'Démarches')
  page.assert_current_path('/admin/demarches')
  page.assert_no_selector 'html[data-turbo-preview]'
  Verify.ouvrir_les_filtres(page)
  %w[Associations Entreprises].each { page.check it, allow_label_click: true }
  page.click_button 'Filtrer'
  page.assert_current_path(/usagers.*associations.*usagers.*entreprises/, url: true)
end

def etiquettes_abregees_sur_une_ligne(page)
  abreges = page.all('.filtre-usagers__abrege').map(&:text)
  hauteurs = page.document.synchronize do
    USAGERS.map { page.find_field(it, visible: :all).find(:xpath, '..').rect.y.round }.uniq.tap { raise Capybara::ExpectationNotMet, 'filtres en cours d’ouverture' unless it.one? }
  end
  raise "étiquettes #{abreges}, hauteurs #{hauteurs}" unless abreges == ['Asso.', 'Entr.', 'Part.'] && page.has_no_css?('.filtre-usagers__complet', wait: 0) && hauteurs.one?

  abreges.join(' ')
end

def filtre_usagers(page)
  cocher_associations_et_entreprises(page)
  etiquettes = etiquettes_abregees_sur_une_ligne(page)
  attendus = Demarche.pour_vocabulaire('associations,entreprises').map(&:titre)
  noms = noms_de_la_liste(page, 'démarches')
  compte = page.find("#{format(LISTE, 'démarches')} [role=status]").text
  raise "en trop #{noms - attendus}, compte #{compte}" unless (noms - attendus).empty? && compte == "#{attendus.size} démarches"

  Verify.evidence(DOSSIER, page, 'demarches-filtre-usagers', "compte=#{compte} en_base=#{attendus.size} une_ligne etiquettes=#{etiquettes}")
  cases_gardees_sur_la_fiche(page, noms.first)
  Demarche.all.find { it.titre == noms.first }.nom
end

def cases_gardees_sur_la_fiche(page, nom)
  page.find("#{format(LISTE, 'démarches')} li a", text: nom, match: :first).click
  page.assert_current_path(%r{/admin/demarches/\d+/edit\?.*usagers}, url: true)
  page.assert_no_text 'Choisissez une démarche dans la liste'
  cochees = USAGERS.select { page.find_field(it, visible: :all).checked? }
  raise "cochées sur la fiche #{cochees}" unless cochees == %w[Associations Entreprises]

  Verify.evidence(DOSSIER, page, 'fiche-filtre-usagers', "fiche=#{nom} cochees=#{cochees.join(',')}")
end

VUES_RECEMMENT = 'nav[aria-labelledby=vues-recemment]'.freeze

def vues_recemment(page, ouvertes)
  page.visit('/admin/demarches')
  liens = page.find(VUES_RECEMMENT).all('a').map(&:text)
  attendus = ouvertes.reverse.uniq
  raise "vues récemment #{liens} != #{attendus}" unless liens == attendus

  fond = page.evaluate_script("getComputedStyle(document.querySelector('main')).backgroundColor")
  raise "fond de la page #{fond}" if ['rgba(0, 0, 0, 0)', 'rgb(255, 255, 255)'].include?(fond)

  Verify.evidence(DOSSIER, page, 'vues-recemment', "liens=#{liens.join(' | ')} fond=#{fond}")
end

def recherche_vide_a_gauche(page)
  Verify.rubrique(page, 'Démarches')
  Verify.rechercher(page, 'zzz-introuvable')
  liste = page.find(format(LISTE, 'démarches'))
  statut = liste.find('[role=status]').text
  raise "statut #{statut}" unless statut == 'Aucune démarche ne contient « zzz-introuvable ».' && liste.has_link?('Effacer la recherche') && liste.has_no_css?('li a', wait: 0)

  Verify.evidence(DOSSIER, page, 'demarches-recherche-vide', "statut=#{statut}")
end

def recherche_sans_resultat(page)
  Verify.rubrique(page, 'Vocabulaires')
  Verify.rechercher(page, 'zzz-introuvable')
  statut = page.find('[role=status]').text
  raise "statut #{statut}" unless statut == 'Aucun vocabulaire ne contient « zzz-introuvable ».' && page.has_no_css?('table', wait: 0)

  Verify.evidence(DOSSIER, page, 'recherche-sans-resultat', "statut=#{statut}")
  effacer_la_recherche(page)
end

def effacer_la_recherche(page)
  page.click_link 'Effacer la recherche'
  page.assert_current_path('/admin/vocabulaires')
  lignes = [Vocabulaire.count, 50].min
  page.assert_selector 'tbody tr', count: lignes
  Verify.evidence(DOSSIER, page, 'recherche-effacee', "url=#{page.current_path} lignes=#{lignes} en_base=#{Vocabulaire.count}")
end

Verify.drive(__FILE__) do |page|
  integree = Solution.joins(:integrations_comme_integree).order(:id).first
  Verify.login(page)
  Verify.check('Solutions list on the left') { solutions_a_gauche(page) }
  Verify.check('Search') { recherche(page, integree) }
  Verify.check('Démarches list and prompt') { invite_et_liste(page) }
  Verify.check('Filters folded') { filtres_replies(page) }
  ouvertes = []
  Verify.check('Filtered row opens the fiche') { ouvertes << liste_gardee_sur_la_fiche(page) }
  Verify.check('Usagers filter') { ouvertes << filtre_usagers(page) }
  Verify.check('Recently viewed, on a grey page') { vues_recemment(page, ouvertes) }
  Verify.check('Search without result on the left') { recherche_vide_a_gauche(page) }
  Verify.check('Joined search') { recherche_jointe(page) }
  Verify.check('Organisations') { organisations(page) }
  Verify.check('Intégrations') { integrations(page) }
  Verify.check('Search without result') { recherche_sans_resultat(page) }
  Verify.check('Démarches') { demarches(page) }
  Verify.check('Proof') { Verify.logout(page) }
end
