require_relative '../harness'

DOSSIER = 'admin-organisation-solutions-recommandees'.freeze
REFUS_DU_TYPE = 'Public ou privé : cette organisation ne peut pas être privée, car des solutions sont recommandées dans des démarches.'.freeze

def resume(page) = page.find('.fr-alert--error', text: 'erreur à corriger')
def lu = ActiveRecord::Base.uncached { yield }

def case_de(page, solution) = page.find("#organisation_solution_ids_#{solution.id}", visible: :all)

def message_de_la_case(page, solution)
  page.find("#organisation_solution_ids_#{solution.id}_messages", visible: :all).text(:all).squish
end

def ouvrir(page, organisation)
  page.visit("/admin/organisations/#{organisation.id}/edit")
  page.assert_selector 'h1', text: organisation.nom
end

def type_refuse(page, ctx)
  ouvrir(page, ctx[:publique])
  page.choose('Privé', allow_label_click: true)
  page.click_button 'Enregistrer'
  resume(page).assert_text REFUS_DU_TYPE
  sous_le_champ = page.find('#organisation_public_ou_prive-messages').text
  raise "message du type : #{sous_le_champ.inspect}" unless sous_le_champ.include?("#{ctx[:a].nom} (1 démarche)")
  raise 'Privé n’est plus choisi' unless page.has_checked_field?('Privé', visible: :all)

  en_base = lu { ctx[:publique].reload.public_ou_prive }
  raise "en base : #{en_base}" unless en_base == 'Public'

  Verify.evidence(DOSSIER, page, 'type', "en_base=#{en_base} message=#{sous_le_champ}")
end

def decocher(page, ctx)
  ouvrir(page, ctx[:publique])
  groupe = Verify.liste_filtrable(page, 'Solutions')
  affichees = Verify.cases_affichees(groupe).map { it[:id] }
  raise "cases affichées au chargement : #{affichees}" unless affichees == ["organisation_solution_ids_#{ctx[:a].id}"]

  groupe.find("label[for='organisation_solution_ids_#{ctx[:a].id}']").click
  page.find('h1').click
  page.click_button 'Enregistrer'
  resume(page).assert_text "#{ctx[:a].nom} ne peut pas être décochée : elle deviendrait privée alors qu’elle est recommandée dans 1 démarche."
  message = message_de_la_case(page, ctx[:a])
  raise "case : cochée=#{case_de(page, ctx[:a]).checked?} message=#{message.inspect}" if case_de(page, ctx[:a]).checked? || !message.end_with?('recochez-la pour continuer.')

  liees = lu { ctx[:publique].reload.solution_ids }
  raise "en base : #{liees}" unless liees == [ctx[:a].id]

  Verify.evidence(DOSSIER, page, 'decochee', "en_base=#{liees} message=#{message}")
end

def case_en_erreur(page, ctx)
  groupe = Verify.liste_filtrable(page, 'Solutions')
  attendue = ["organisation_solution_ids_#{ctx[:a].id}"]
  raise "après l’erreur : #{Verify.cases_affichees(groupe).map { it[:id] }}" unless Verify.cases_affichees(groupe).map { it[:id] } == attendue

  Verify.filtrer(groupe, 'zzz')
  groupe.assert_no_selector "label[for='organisation_solution_ids_#{ctx[:a].id}']"
  groupe.click_button 'Effacer le filtre des solutions'
  groupe.assert_selector "label[for='organisation_solution_ids_#{ctx[:a].id}']"
  apres = Verify.cases_affichees(groupe).map { it[:id] }
  raise "après le filtre effacé : #{apres}" unless apres == attendue

  Verify.evidence(DOSSIER, page, 'case-en-erreur', "affichees=#{apres}")
end

def cocher(page, ctx)
  ouvrir(page, ctx[:privee])
  Verify.choisir(page, 'Solutions', ctx[:b].libelle_admin)
  page.click_button 'Enregistrer'
  resume(page).assert_text "#{ctx[:b].nom} ne peut pas être cochée : elle deviendrait privée alors qu’elle est recommandée dans 1 démarche."
  message = message_de_la_case(page, ctx[:b])
  raise "case : cochée=#{case_de(page, ctx[:b]).checked?} message=#{message.inspect}" unless case_de(page, ctx[:b]).checked? && message.end_with?('décochez-la pour continuer.')

  liees = lu { ctx[:privee].reload.solution_ids }
  raise "en base : #{liees}" unless liees.empty?

  Verify.evidence(DOSSIER, page, 'cochee', "en_base=#{liees} message=#{message}")
end

def supprimer(page, ctx)
  ouvrir(page, ctx[:publique])
  page.accept_confirm { page.click_button 'Supprimer cette organisation' }
  refus = "« #{ctx[:publique].nom} » ne peut pas être supprimée : ces solutions deviendraient privées alors qu’elles sont recommandées dans des démarches : #{ctx[:a].nom} (1 démarche)."
  resume(page).assert_text refus
  page.assert_selector 'h1', text: ctx[:publique].nom
  en_base = lu { Organisation.where(id: ctx[:publique].id).count }
  raise 'organisation supprimée' unless en_base == 1

  Verify.evidence(DOSSIER, page, 'suppression', "en_base=#{en_base}")
end

def preparer(nom)
  publique = Organisation.create!(nom:, public_ou_prive: 'Public')
  a = Solution.create!(nom: "#{nom} a", categorie: 'brique_logicielle', organisations: [publique])
  b = Solution.create!(nom: "#{nom} b", categorie: 'api', a_une_fiche: true)
  demarche = Demarche.create!(nom:)
  [a, b].each { Recommandation.create!(demarche:, solution: it, niveau: :niveau_2) }
  { publique:, privee: Organisation.create!(nom: "#{nom} privée", public_ou_prive: 'Privé'), a:, b: }
end

def nettoyer(nom)
  Demarche.where(nom:).destroy_all
  Solution.where(nom: ["#{nom} a", "#{nom} b"]).destroy_all
  Organisation.where(nom: [nom, "#{nom} privée"]).destroy_all
end

Verify.drive(__FILE__) do |page|
  nom = "Vérif verify-map #{Verify.browser}"
  nettoyer(nom)
  ctx = preparer(nom)
  Verify.login(page)

  Verify.check('Type') { type_refuse(page, ctx) }
  Verify.check('Uncheck') { decocher(page, ctx) }
  Verify.check('Box in error') { case_en_erreur(page, ctx) }
  Verify.check('Check') { cocher(page, ctx) }
  Verify.check('Delete') { supprimer(page, ctx) }
  Verify.check('Proof') do
    Verify.captures_presentes(DOSSIER, %w[type decochee case-en-erreur cochee suppression])
    page.accept_confirm('Quitter sans enregistrer les modifications ?') { page.click_button 'Se déconnecter' }
    page.assert_no_selector :button, 'Se déconnecter'
  end
ensure
  nettoyer(nom)
end
