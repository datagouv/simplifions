module FenetreOuverte
  def ouvrir(fenetre)
    cadre = fenetre.find('turbo-frame', visible: :all)
    get cadre['src']
    html = Nokogiri::HTML.fragment(fenetre.native.to_html)
    html.at_css("turbo-frame##{cadre[:id]}").inner_html = contenu_du_cadre(cadre[:id])
    Capybara.string(html.to_html).find('dialog', visible: :all)
  end

  def contenu_du_cadre(id) = Nokogiri::HTML.fragment(response.body).at_css("turbo-frame##{id}").inner_html
end

RSpec.configure { it.include FenetreOuverte, type: :request }
