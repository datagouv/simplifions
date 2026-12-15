require_relative '../harness'

DOSSIER = 'infolettre'.freeze
CHAMP = 'Votre adresse e-mail (ex. : nom@example.com)'.freeze
ECHEC = 'L’inscription n’a pas pu se faire. Réessayez dans quelques minutes.'.freeze
ENVOYEE = 'Si l’adresse est valide, vous allez recevoir un e-mail pour confirmer votre inscription.'.freeze
TROP = 'Trop de demandes en peu de temps : réessayez dans une minute.'.freeze

def sans_brevo!
  raise 'credentials.brevo_api_key présent en développement : la vérif appellerait Brevo' if Rails.application.credentials.brevo_api_key
end

def bloc_au_dessus_du_pied(page)
  page.visit('/demarches')
  page.find('#infolettre').assert_selector('h2', text: 'Abonnez-vous à notre lettre d’information')
  suivant = page.evaluate_script("document.getElementById('infolettre').nextElementSibling.id")
  raise "élément après le bloc : #{suivant}" unless suivant == 'footer'

  page.scroll_to(page.find('#infolettre'))
  Verify.evidence(DOSSIER, page, 'bloc', "url=/demarches suivant=#{suivant}")
end

def tabulation(page)
  page.find_field(CHAMP).send_keys(:tab)
  focus = page.evaluate_script('document.activeElement.textContent.trim()')
  raise "focus après Tab : #{focus.inspect}" unless focus == 'S’abonner'
end

def adresse_mal_ecrite(page)
  page.visit('/demarches')
  page.fill_in CHAMP, with: 'nom@'
  page.click_button 'S’abonner'
  valide = page.find_field(CHAMP).evaluate_script('this.validity.valid')
  ancre = page.evaluate_script('location.hash')
  raise "valide=#{valide} ancre=#{ancre}" unless valide == false && ancre == ''

  Verify.evidence(DOSSIER, page, 'adresse-mal-ecrite', "valide=#{valide} ancre=#{ancre.inspect}")
end

def envoyer(page, email, reference: nil)
  page.visit('/demarches')
  page.execute_script("document.querySelector('[name=\"infolettre[reference]\"]').value = '#{reference}'") if reference
  page.fill_in CHAMP, with: email
  page.click_button 'S’abonner'
end

def message_au_bloc(page, texte, etape)
  page.find('#infolettre').assert_text(texte)
  page.assert_current_path('/demarches')
  ancre = page.evaluate_script('location.hash')
  raise "ancre #{ancre}" unless ancre == '#infolettre_email'

  Verify.evidence(DOSSIER, page, etape, "url=/demarches#{ancre} message=#{texte}")
end

def echec(page)
  envoyer(page, 'verif@example.com')
  message_au_bloc(page, ECHEC, 'echec')
  focus = page.evaluate_script("[document.activeElement.type, document.activeElement.getAttribute('aria-invalid')]")
  raise "focus : #{focus}" unless focus == ['email', nil]
end

def champ_piege(page)
  envoyer(page, 'robot@example.com', reference: 'robot')
  message_au_bloc(page, ENVOYEE, 'champ-piege')
end

def limite(page)
  envoyer(page, 'verif@example.com')
  page.find('#infolettre').assert_text(ECHEC)
  envoyer(page, 'verif@example.com')
  message_au_bloc(page, TROP, 'limite')
end

def mobile(page)
  page.current_window.resize_to(375, 812)
  page.visit('/demarches')
  page.scroll_to(page.find('#infolettre'))
  page.find('#infolettre').assert_selector(:button, 'S’abonner')
  largeurs = page.evaluate_script('[document.documentElement.scrollWidth, window.innerWidth]')
  raise "défilement horizontal : #{largeurs}" if largeurs.first > largeurs.last

  Verify.evidence(DOSSIER, page, 'mobile', "scrollWidth=#{largeurs.first} innerWidth=#{largeurs.last}")
  page.current_window.resize_to(1280, 1024)
end

def confirmation(page)
  page.visit('/infolettre/confirmee')
  page.assert_current_path('/')
  page.find('main .fr-alert').assert_text('Votre inscription est confirmée')
  Verify.evidence(DOSSIER, page, 'confirmation', "url=#{page.current_path}")
end

def sans_bloc_dans_l_admin(page)
  page.visit('/admin/connexion')
  page.assert_no_selector('#infolettre')
  Verify.login(page)
  page.visit('/admin')
  page.assert_no_selector('#infolettre')
  Verify.evidence(DOSSIER, page, 'admin', 'admin/connexion et admin : aucun bloc')
  Verify.logout(page)
end

Verify.drive(__FILE__) do |page|
  sans_brevo!
  page.current_window.resize_to(1280, 1024)
  Verify.check('Block') { bloc_au_dessus_du_pied(page) }
  Verify.check('Keyboard') { tabulation(page) }
  Verify.check('Malformed address') { adresse_mal_ecrite(page) }
  Verify.check('Brevo unreachable') { echec(page) }
  Verify.check('Trap field') { champ_piege(page) }
  Verify.check('Limit') { limite(page) }
  Verify.check('Mobile') { mobile(page) }
  Verify.check('Confirmation') { confirmation(page) }
  Verify.check('Admin') { sans_bloc_dans_l_admin(page) }
  Verify.check('Proof') do
    Verify.captures_presentes(DOSSIER, %w[bloc adresse-mal-ecrite echec champ-piege limite mobile confirmation admin])
  end
end
