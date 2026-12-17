require 'capybara'
require 'selenium-webdriver'
require 'socket'

module Verify
  PORT = 3101
  ROOT = Rails.root.join('tmp/verify')
  ADMIN = { email: 'verif@simplifions.local', password: 'verif-simplifions-2026' }.freeze
  BARRE_DEMARCHE = '#etat-de-la-demarche'.freeze
  CONTAINER_IP = Socket.ip_address_list.find(&:ipv4_private?).ip_address

  def self.chrome(app, javascript: true)
    options = Selenium::WebDriver::Chrome::Options.new
    %w[--headless=new --window-size=1280,1024 --lang=fr-FR].each { |flag| options.add_argument(flag) }
    options.add_argument("--unsafely-treat-insecure-origin-as-secure=http://#{CONTAINER_IP}:#{PORT}")
    options.add_argument('--blink-settings=scriptEnabled=false') unless javascript
    Capybara::Selenium::Driver.new(app, browser: :remote, url: 'http://chrome:4444', options:)
  end

  def self.firefox(app, javascript: true)
    options = Selenium::WebDriver::Firefox::Options.new
    %w[-headless --width=1280 --height=1024].each { |flag| options.add_argument(flag) }
    options.add_preference('intl.accept_languages', 'fr-FR,fr')
    options.add_preference('dom.securecontext.allowlist', CONTAINER_IP)
    options.add_preference('javascript.enabled', false) unless javascript
    options.add_preference('security.warn_submit_secure_to_insecure', false)
    Capybara::Selenium::Driver.new(app, browser: :remote, url: 'http://firefox:4444', options:)
  end

  Capybara.register_driver(:verify_chrome) { chrome(it) }
  Capybara.register_driver(:verify_firefox) { firefox(it) }
  Capybara.register_driver(:verify_chrome_sans_js) { chrome(it, javascript: false) }
  Capybara.register_driver(:verify_firefox_sans_js) { firefox(it, javascript: false) }

  class Halt < StandardError; end

  def self.browser = ENV.fetch('VERIFY_BROWSER', 'chrome')

  def self.session(javascript: true)
    Capybara.server = :puma, { Silent: true }
    Capybara.server_host = '0.0.0.0'
    Capybara.server_port = PORT
    Capybara.app_host = "http://#{CONTAINER_IP}:#{PORT}"
    Capybara.default_max_wait_time = 5
    Capybara::Session.new(:"verify_#{browser}#{'_sans_js' unless javascript}", Rails.application).tap { (@sessions ||= []) << it }
  end

  def self.drive(file)
    @feature = File.basename(file, '.rb')
    @sessions = []
    ensure_admin
    yield @page = session
  rescue Halt
    nil
  rescue StandardError => e
    report_failure('outside a check', e)
  ensure
    @sessions.each(&:quit)
    puts "evidence tmp/verify/#{@feature}/"
  end

  def self.check(label)
    yield.tap { puts "PASS #{label}" }
  rescue Halt
    raise
  rescue StandardError => e
    report_failure(label, e)
    raise Halt
  end

  def self.report_failure(label, error)
    puts "FAIL #{label}: #{error.class} #{error.message.squish.truncate(400)}"
    evidence(@feature, @page, 'echec') if @page
  rescue StandardError
    nil
  end

  def self.ensure_admin
    Admin.find_or_create_by!(email: ADMIN[:email]) { |admin| admin.password = ADMIN[:password] }
  end

  def self.remove_admin = Admin.where(email: ADMIN[:email]).destroy_all

  def self.vocabulaire_complet?
    Vocabulaire.where.not(nature: nil).count == 6 && Vocabulaire.categorie_type_solution.exists?(slug: 'api')
  end

  def self.login(page)
    page.visit('/admin/connexion')
    return if page.current_path == '/admin'

    page.fill_in 'Adresse e-mail', with: ADMIN[:email]
    page.fill_in 'Mot de passe', with: ADMIN[:password]
    page.click_button 'Se connecter'
    page.assert_text 'Connecté.'
  end

  def self.logout(page)
    page.click_button 'Se déconnecter'
    page.assert_no_selector :button, 'Se déconnecter'
  end

  def self.evidence(feature, page, name, read_back = nil)
    dir = ROOT.join(feature)
    dir.mkpath
    page.save_screenshot(dir.join("#{browser}-#{name}.png").to_s)
    return unless read_back

    dir.join('read-back.txt').open('a') { |f| f.puts "#{Time.now.utc.iso8601} #{browser} #{name}: #{read_back}" }
  end

  module Etapes
    SUPPRESSION_IMMEDIATE = 'La suppression est immédiate, même pendant un brouillon : « Abandonner le brouillon » ne la remet pas.'.freeze

    def rubrique(page, nom)
      page.assert_no_selector 'html[data-turbo-preview]'
      menu = page.find("nav[aria-label='Menu de l’administration']")
      menu.click_button('Référentiels') unless menu.has_link?(nom, wait: 0)
      lien = menu.find_link(nom)
      chemin = URI(lien[:href]).path
      page.execute_script('document.body.dataset.pageQuittee = ""')
      lien.click
      page.assert_no_selector 'body[data-page-quittee]'
      page.assert_current_path(chemin)
      page.assert_no_selector 'html[data-turbo-preview]'
    end

    def rechercher(page, texte)
      page.assert_no_selector 'html[data-turbo-preview]'
      page.fill_in 'Rechercher', with: texte
      page.click_button 'Rechercher'
      page.assert_current_path(/[?&]q=/, url: true) { |uri| URI.decode_www_form(uri.query.to_s).to_h['q'] == texte }
    end

    def ouvrir_les_filtres(page)
      page.assert_no_selector 'html[data-turbo-preview]'
      page.document.synchronize do
        bouton = page.find('button[aria-controls=filtres-de-la-liste]')
        bouton.click if bouton['aria-expanded'] == 'false'
        page.find_field('État', visible: true, wait: 1)
      end
    end

    def ouvrir_les_filtres_et_choisir(page, etat)
      ouvrir_les_filtres(page)
      page.select etat, from: 'État'
      page.click_button 'Filtrer'
    end

    def ouvrir_depuis_la_liste(page, nom)
      rechercher(page, nom)
      if page.has_css?('tbody', wait: 0)
        page.within('tbody') { page.click_link nom, exact_text: true }
      else
        ligne_de_la_liste(page, nom).click
      end
      page.assert_no_selector 'html[data-turbo-preview]'
    end

    def ligne_de_la_liste(page, nom)
      gras = "span[contains(@class, 'fr-text--bold')]"
      texte = "normalize-space(.//#{gras})"
      page.find(:xpath, "//nav[starts-with(@aria-label, 'Liste des')]//li/a[#{texte} = #{nom.inspect} or substring(#{texte}, string-length(#{texte}) - #{nom.length}) = #{" #{nom}".inspect}]", match: :first)
    end

    def ouvrir_fiche(page, nom)
      rubrique(page, 'Démarches')
      ouvrir_depuis_la_liste(page, nom)
      page.assert_selector 'h1', text: nom
    end

    def ouvrir_solution(page, nom)
      rubrique(page, 'Solutions')
      ouvrir_depuis_la_liste(page, nom)
      page.find_field('Nom', with: nom)
    end

    def fenetre(page, bouton)
      montrer(page, bouton)
      page.click_button bouton, match: :first
      page.find('dialog[open]')
    end

    def modifier_dans_la_fenetre(page, bouton, champs)
      fenetre(page, bouton).then { |dialog| champs.each { |champ, valeur| dialog.fill_in champ, with: valeur } }
      page.find('dialog[open]').click_button 'Enregistrer'
    end

    def montrer(page, bouton) = page.has_button?(bouton, wait: 0) || deplier_les_cartes(page)

    def deplier_les_cartes(page)
      onglet(page, 'Solutions recommandées') if page.has_css?('[role=tab][aria-selected=false]', text: /\ASolutions recommandées/, wait: 0)
      page.all('.cartes-recommandees [data-section-depliable-target=bouton][aria-expanded=false]').each(&:click)
    end

    def modifier_la_fiche(page, champs)
      onglet(page, 'Fiche') if page.has_css?('[role=tab][aria-selected=false]', text: /\AFiche/, wait: 0)
      formulaire = page.find('#formulaire-fiche')
      champs.each { |champ, valeur| formulaire.fill_in champ, with: valeur }
      page.find('aside.admin-panneau').click_button 'Enregistrer'
    end

    def ajouter_une_solution_recommandee(page, solution, champs = {})
      dialog = fenetre(page, 'Ajouter une solution recommandée')
      choisir(dialog, 'Solution (obligatoire)', solution.libelle_admin.squish)
      champs.each { |champ, valeur| dialog.fill_in champ, with: valeur }
      dialog.click_button 'Enregistrer'
      page.assert_selector '#message-recommandations .fr-valid-text', text: solution.libelle_admin
    end

    def modifier_la_carte(page, solution, champs)
      deplier_les_cartes(page)
      carte = page.find('.cartes-recommandees h3', exact_text: solution.libelle_admin).ancestor('li[id^="recommandation_"]')
      depliage = carte.find('[data-section-depliable-target=bouton]')
      depliage.click if depliage['aria-expanded'] == 'false'
      champs.each { |champ, valeur| carte.fill_in champ, with: valeur }
      carte.click_button "Enregistrer le contenu de #{solution.libelle_admin}"
      page.assert_selector "##{carte[:id]} [id^=message-contenu] .fr-valid-text", text: solution.libelle_admin
    end

    def ranger_la_carte(page, solution, rang)
      deplier_les_cartes(page)
      bouton = page.find('#changer-l-ordre')
      bouton.click if bouton['aria-expanded'] == 'false'
      carte = page.find('.cartes-recommandees h3', exact_text: solution.libelle_admin).ancestor('li[id^="recommandation_"]')
      carte.fill_in('Position', with: rang).send_keys(:enter)
      page.assert_selector '#message-recommandations .fr-valid-text', text: 'déplacée en position'
    end

    def glisser(page, message, texte)
      %w[drag_to actions].find do |methode|
        source, cible = yield
        methode == 'drag_to' ? source.drag_to(cible) : page.driver.browser.action.click_and_hold(source.native).move_to(cible.native).move_by(0, -5).release.perform
        page.has_selector?(message, text: texte, wait: 5)
      end || raise('glisser-déposer sans effet (drag_to et actions Selenium)')
    end

    def cartes_de_la_fiche(page)
      deplier_les_cartes(page)
      page.all('.cartes-recommandees li[id^="recommandation_"]')
    end

    def onglet(page, libelle)
      bouton = page.find('[role=tab]', text: /\A#{libelle}/)
      3.times do
        page.scroll_to(bouton, align: :center)
        bouton.click
        break if page.has_selector?('[role=tab][aria-selected=true]', text: /\A#{libelle}/, wait: 1)
      end
      page.assert_selector '[role=tab][aria-selected=true]', text: /\A#{libelle}/
    end

    def demande_avant_de_partir(page, question, &)
      message = page.dismiss_confirm(&)
      raise "confirmation #{message.inspect}" unless message == question
    end

    def question_de_suppression(question, publiee) = publiee ? "#{question} #{SUPPRESSION_IMMEDIATE}" : question

    def refuser_la_suppression(page, bouton, attendue)
      message = page.dismiss_confirm { page.click_button bouton }
      raise "confirmation #{message.inspect} au lieu de #{attendue.inspect}" unless message == attendue

      message
    end

    def refuser_la_suppression_de_la_fiche(page, publiee, avertissement = SUPPRESSION_IMMEDIATE)
      message = page.dismiss_confirm { page.click_button 'Supprimer' }
      forme = message.match?(/\ASupprimer « .+ » \?( #{Regexp.escape(avertissement)})?\z/) && message.end_with?(" #{avertissement}") == publiee
      raise "confirmation de la fiche #{message.inspect}, avertissement attendu : #{publiee}" unless forme

      message
    end

    def titre_public(page, slug)
      page.visit("/demarches/#{slug}")
      page.find('h1').text.tap { page.visit('/admin') }
    end

    def captures_presentes(dossier, etapes)
      manquantes = etapes.reject { Verify::ROOT.join(dossier, "#{Verify.browser}-#{it}.png").exist? }
      raise "captures manquantes #{manquantes}" if manquantes.any?
    end

    def liste_filtrable(zone, legende) = zone.find(:xpath, ".//fieldset[@data-controller='liste-filtrable'][legend[normalize-space()='#{legende}']]")
    def champ_de_filtre(groupe) = groupe.find('[data-liste-filtrable-target=filtre], [data-choix-filtrable-target=filtre]')
    def filtrer(groupe, texte) = champ_de_filtre(groupe).set(texte)
    def cases_affichees(groupe) = groupe.all('[data-liste-filtrable-target=element]:not(.fr-hidden) input, [data-choix-filtrable-target=element]:not(.fr-hidden) input', visible: :all)

    def choisir(page, libelle, nom)
      return page.select(nom, from: libelle) if page.has_select?(libelle, wait: 0)

      groupe = page.find(:fieldset, libelle, visible: :all)
      filtrer(groupe, I18n.transliterate(nom).scan(/[[:alnum:]]+/).join(' ')) if groupe.has_css?('[data-liste-filtrable-target=filtre], [data-choix-filtrable-target=filtre]', wait: 2)
      groupe.all('[data-choix-filtrable-target=element]:not(.fr-hidden), [data-liste-filtrable-target=element]:not(.fr-hidden), label').find { it.tag_name == 'label' ? it.text(:all).squish == nom : it['data-choix-filtrable-nom'] == nom }
            &.then { it.tag_name == 'label' ? it : it.find('label') }&.click || raise("aucun choix « #{nom} » dans #{libelle}")
    end

    def plus_tard(page)
      return unless page.has_css?('dialog[open]', text: 'Cocher l’intégration dans les démarches', wait: 3)

      page.find('dialog[open]').click_button 'Plus tard'
      page.assert_no_selector 'dialog[open]'
    end

    def case_en_production(groupe) = groupe.all('[data-liste-filtrable-target=production]', visible: :all).first

    def cocher_l_integration(dialog, cible)
      liste = liste_filtrable(dialog, 'Intégrations') if dialog.has_css?('fieldset[data-controller=liste-filtrable]', wait: 0)
      production = liste && case_en_production(liste)
      liste.find("label[for='#{production[:id]}']").click if production&.checked? && cible.statut != Integration::STATUT_EN_PRODUCTION
      filtrer(liste, I18n.transliterate(cible.libelle).scan(/[[:alnum:]]+/).join(' ')) if liste
      dialog.find("label[for=demarche_integration_ids_#{cible.id}]").click
    end

    def liens_d_aide(zone) = zone.all('a:has(.fr-icon-question-line)').map { |lien| lien.text(:all).strip }
    def lien_nomme(zone, nom) = zone.all('a').find { |lien| (lien['aria-label'] || lien.text(:all).strip) == nom } || raise("aucun lien nommé #{nom}")
    def enregistrer_desactive?(page) = page.find('button[data-enregistrer]:not([hidden])', visible: :all).disabled?
    def focus_sur(page) = page.evaluate_script('document.activeElement.id')
  end

  extend Etapes
end
