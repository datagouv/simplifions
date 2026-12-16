[['API', 'api', 'api'], ['Jeu de données', 'jeu-de-donnees', 'base_de_donnees'],
 ['Système d’information source', 'systeme-d-information-source', 'systeme_source']].each do |nom, slug, nature|
  Vocabulaire.create_with(nom:, slug:, categorie: 'solution').find_or_create_by!(nature:)
end

unless Vocabulaire.categorie_type_solution.exists?
  ['Portail usagers', 'Portail agent', 'Profil acheteur', 'API', 'Formulaire en ligne', 'Base de tiers',
   "Service d'authentification", "Hub d'échange", 'Annuaire en ligne'].each do |nom|
    Vocabulaire.create!(nom:, slug: nom.parameterize, categorie: 'type_solution')
  end
end
