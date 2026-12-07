require_relative '../harness'

DOSSIER = 'admin-historique'.freeze
ATTENTE_FICHE = 15
ADMIN_EMAIL = Verify::ADMIN[:email]

def evenements(demarche) = ActiveRecord::Base.uncached { demarche.versions.reload.map(&:event) }

def premiere_version_de_l_historique(page, demarche, nom, (etape, titre))
  page.find(Verify::BARRE_DEMARCHE).click_link 'Voir l’historique'
  page.assert_current_path("/admin/historique/demarches/#{demarche.id}")
  version = page.first('main section')
  titre_lu = version.find('h2').text
  ligne = version.first('tbody tr').all('th, td').map(&:text)
  raise "#{etape} : titre #{titre_lu}" unless titre_lu.start_with?("#{titre} par #{ADMIN_EMAIL} le ")
  raise "#{etape} : ligne #{ligne}" unless ligne == ['Nom', nom, "#{nom} brouillon"]

  Verify.evidence(DOSSIER, page, etape, "titre=#{titre_lu} ligne=#{ligne} evenements=#{evenements(demarche)}")
  page.click_link 'Retour à la fiche'
  page.assert_selector :field, 'Nom'
  page.assert_no_selector 'html[data-turbo-preview]'
end

def creee_par_l_import(page, nom)
  demarche = PaperTrail.request(whodunnit: 'Import Grist') { Demarche.create!(nom:, cree_le: Time.zone.local(2025, 9, 29)) }
  Verify.ouvrir_fiche(page, nom)
  historique = page.find("#{Verify::BARRE_DEMARCHE} section[aria-labelledby='historique-de-la-fiche']")
  historique.assert_text 'Création 29/09/2025', normalize_ws: true
  historique.assert_selector :link, 'Voir l’historique'
  historique.assert_no_text 'Créée par'
  Verify.evidence(DOSSIER, page, 'creee', "historique=#{historique.text.squish}")
  demarche
end

def renommee_par_l_admin(page, demarche, renommee)
  Verify.modifier_la_fiche(page, 'Nom' => renommee)
  page.assert_text "« #{renommee} » enregistré.", wait: ATTENTE_FICHE
  auteurs = ActiveRecord::Base.uncached { demarche.versions.reload.map(&:whodunnit) }
  raise "auteurs #{auteurs}" unless auteurs == ['Import Grist', Admin.find_by(email: ADMIN_EMAIL).id.to_s]

  Verify.evidence(DOSSIER, page, 'modifiee', "versions=#{auteurs}")
end

def titres_de_l_historique(page)
  titres = page.all('main section h2').map(&:text)
  attendus = ["Modification par #{ADMIN_EMAIL}", 'Création par Import Grist']
  raise "titres #{titres}" unless titres.size == 2 && titres.zip(attendus).all? { |titre, debut| titre.start_with?(debut) }

  titres
end

def page_historique(page, demarche, nom, renommee)
  page.find(Verify::BARRE_DEMARCHE).click_link 'Voir l’historique'
  page.assert_current_path("/admin/historique/demarches/#{demarche.id}")
  titres = titres_de_l_historique(page)
  ligne = page.first('main section tbody tr').all('th, td').map(&:text)
  raise "ligne #{ligne}" unless ligne == ['Nom', nom, renommee]

  Verify.evidence(DOSSIER, page, 'page', "titres=#{titres} premiere_ligne=#{ligne}")
end

def historique_mobile(page)
  page.current_window.resize_to(375, 800)
  debord = page.evaluate_script('document.documentElement.scrollWidth - document.documentElement.clientWidth')
  raise "375 px : débord #{debord}" if debord.positive?

  Verify.evidence(DOSSIER, page, 'mobile', "debord=#{debord}")
  page.current_window.resize_to(1280, 1024)
end

def retour_a_la_fiche(page, renommee)
  page.click_link 'Retour à la fiche'
  page.assert_selector 'h1', exact_text: renommee
  Verify.evidence(DOSSIER, page, 'retour', "chemin=#{page.current_path}")
end

def brouillon(page, demarche, nom)
  demarche.update!(slug: "verif-verify-map-historique-#{Verify.browser}", visible: true)
  page.refresh
  Verify.modifier_la_fiche(page, 'Nom' => "#{nom} brouillon")
  page.assert_text 'brouillon enregistré', wait: ATTENTE_FICHE
  premiere_version_de_l_historique(page, demarche, nom, ['brouillon', 'Modification en brouillon'])
end

def publication(page, demarche, nom)
  page.click_button 'Publier'
  page.assert_no_selector Verify::BARRE_DEMARCHE, text: /Brouillon non publié/i, wait: ATTENTE_FICHE
  page.assert_selector 'h1', exact_text: "#{nom} brouillon"
  premiere_version_de_l_historique(page, demarche, nom, ['publication', 'Publication du brouillon'])
end

def abandon(page, demarche, nom)
  Verify.modifier_la_fiche(page, 'Nom' => nom)
  page.assert_text 'brouillon enregistré', wait: ATTENTE_FICHE
  page.accept_confirm { page.click_button 'Abandonner le brouillon' }
  page.assert_text 'abandonné', wait: ATTENTE_FICHE
  premiere_version_de_l_historique(page, demarche, nom, ['abandon', 'Abandon du brouillon'])
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  renommee = "#{nom} renommée"
  Verify.login(page)
  demarche = Verify.check('Created') { creee_par_l_import(page, nom) }
  Verify.check('Updated') { renommee_par_l_admin(page, demarche, renommee) }
  Verify.check('History') { page_historique(page, demarche, nom, renommee) }
  Verify.check('Mobile') { historique_mobile(page) }
  Verify.check('Back') { retour_a_la_fiche(page, renommee) }
  Verify.check('Draft') { brouillon(page, demarche, renommee) }
  Verify.check('Publication') { publication(page, demarche, renommee) }
  Verify.check('Abandon') { abandon(page, demarche, renommee) }
  Verify.check('Proof') { raise "événements #{evenements(demarche)}" unless evenements(demarche).last(4) == %w[brouillon publication brouillon abandon] }
ensure
  page.current_window.resize_to(1280, 1024)
  ids = Demarche.where('nom LIKE ?', "#{nom}%").ids
  Demarche.where(id: ids).destroy_all
  PaperTrail::Version.where(item_type: 'Demarche', item_id: ids).delete_all
end
