require_relative '../harness'

DOSSIER = 'carte-systemes-sources'.freeze

def que_des_sources?(recommandation) = recommandation.donnees_attendues.any? && recommandation.donnees_attendues.all?(&:categorie_systeme_source?)

def recommandation_a_sources
  Recommandation.niveau_2.recuperer.parues.joins(:demarche).merge(Demarche.visibles).find { que_des_sources?(it) && it.moyens_acces.any? }
end

def carte(page, recommandation) = page.find("##{ActionView::RecordIdentifier.dom_id(recommandation)}")

def mots(page, recommandation)
  page.visit("/demarches/#{recommandation.demarche.slug}")
  zone = carte(page, recommandation)
  zone.find('button', text: 'Par cette solution directement').click
  titre = zone.find('b', text: 'Systèmes d’information sources utiles pour ce cas d’usage').text
  champ = zone.find_field('Filtrer les systèmes d’information sources')
  endpoint = zone.text(:all).match?(/endpoint/i)
  raise "endpoint dans la carte (#{titre})" if endpoint

  Verify.evidence(DOSSIER, page, 'mots', "slug=#{recommandation.demarche.slug} carte=#{recommandation.solution.nom} titre=#{titre} endpoint=#{endpoint}")
  champ
end

def annonce(page, champ)
  champ.set('zzzz')
  page.assert_selector('[role=status]', text: '0 système d’information source', visible: :all)
  Verify.evidence(DOSSIER, page, 'annonce', "annonce=#{champ.find(:xpath, 'ancestor::*[@data-controller="endpoints"]').find('[role=status]', visible: :all).text(:all)}")
end

def compteurs(page, recommandation)
  tuile = carte(page, recommandation).first('.solution-integratrice-card', visible: :all).text(:all).squish
  compteur = tuile.include?("données « #{recommandation.solution.nom} »") || tuile.include?('Donnée intégrée')
  raise "tuile=#{tuile}" unless compteur && tuile.include?('données au total pour ce cas d’usage')

  Verify.evidence(DOSSIER, page, 'compteurs', "tuile=#{tuile}")
end

Verify.drive(__FILE__) do |page|
  recommandation = recommandation_a_sources
  champ = nil
  Verify.check('Mots') { champ = mots(page, recommandation || raise('aucune recommandation à systèmes sources en base : voir Preconditions')) }
  Verify.check('Annonce') { annonce(page, champ) }
  Verify.check('Compteurs') { compteurs(page, recommandation) }
  Verify.check('Proof') { Verify.evidence(DOSSIER, page, 'fin') }
end
