require_relative '../harness'

DOSSIER = 'adresse-du-site'.freeze
ADRESSE = 'https://simplifions.data.gouv.fr'.freeze

def adresses_annoncees(page)
  page.evaluate_script("[document.querySelector('link[rel=canonical]').href, document.querySelector('meta[property=\"og:url\"]')?.content]")
end

def fiche(page, slug)
  page.visit("/demarches/#{slug}")
  canonical, og_url = adresses_annoncees(page)
  attendue = "#{ADRESSE}/demarches/#{slug}"
  raise "canonical=#{canonical} og:url=#{og_url}" unless canonical == attendue && og_url == attendue
  raise "servie par #{page.current_url}" if page.current_url.start_with?(ADRESSE)

  Verify.evidence(DOSSIER, page, 'fiche', "servie par #{page.current_url} canonical=#{canonical} og:url=#{og_url}")
end

def sitemap(page)
  page.visit('/sitemap.xml')
  urls = page.evaluate_script("Array.from(document.getElementsByTagName('loc')).map(loc => loc.textContent)")
  autres = urls.reject { it.start_with?("#{ADRESSE}/") }
  raise "#{urls.size} loc, hors adresse : #{autres.first(3)}" if urls.empty? || autres.any? || urls.exclude?("#{ADRESSE}/demarches")

  Verify.evidence(DOSSIER, page, 'sitemap', "#{urls.size} loc, toutes en #{ADRESSE}/")
end

def introuvable(page)
  config = Rails.application.env_config
  precedente = config['action_dispatch.show_detailed_exceptions']
  config['action_dispatch.show_detailed_exceptions'] = false
  page.visit('/page-inexistante?source=verif')
  page.assert_selector('h1', text: 'Page non trouvée')
  canonical = adresses_annoncees(page).first
  raise "canonical=#{canonical}" unless canonical == "#{ADRESSE}/page-inexistante?source=verif"

  Verify.evidence(DOSSIER, page, 'introuvable', "canonical=#{canonical}")
ensure
  config['action_dispatch.show_detailed_exceptions'] = precedente
end

def hors_production(page, slug)
  Rails.configuration.x.adresse_du_site = nil
  page.visit("/demarches/#{slug}")
  canonical = adresses_annoncees(page).first
  raise "canonical=#{canonical}" unless canonical.start_with?(Capybara.app_host)

  Verify.evidence(DOSSIER, page, 'hors-production', "canonical=#{canonical}")
end

begin
  Rails.configuration.x.adresse_du_site = ADRESSE
  slug = Demarche.visibles.first.slug
  Verify.drive(__FILE__) do |page|
    Verify.check('Fiche') { fiche(page, slug) }
    Verify.check('Sitemap') { sitemap(page) }
    Verify.check('Introuvable') { introuvable(page) }
    Verify.check('Hors production') { hors_production(page, slug) }
    Verify.check('Proof') { Verify.captures_presentes(DOSSIER, %w[fiche sitemap introuvable hors-production]) }
  end
ensure
  Rails.configuration.x.adresse_du_site = nil
end
