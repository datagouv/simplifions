module SolutionsHelper
  INTRO_USAGERS = { integrees: 'Solution intégrant des données des', fournies: 'Solution fournissant des données des' }.freeze

  def public_vise_de_solution(solution)
    { intro_usagers: INTRO_USAGERS.fetch(solution.donnees_affichees, 'Solution pour les'),
      intro_acteurs: { tous: 'Solution à destination de', autres: 'Solution à destination des' } }
  end

  def donnees_de_la_brique(donnees, solution, brique)
    "#{donnees_utilisables(donnees)} par « #{solution.nom} » via « #{brique.nom} »"
  end

  def donnees_utilisables(donnees)
    jeux, api = donnees.partition(&:categorie_base_de_donnees?)
    return (donnees.one? ? 'L’API utilisable' : "#{donnees.size} API utilisables") if jeux.empty?
    return (donnees.one? ? 'Le jeu de données utilisable' : "#{donnees.size} jeux de données utilisables") if api.empty?

    "#{donnees.size} API et jeux de données utilisables"
  end

  def couverture_hors_source(solution, demarche)
    return if demarche.id.in?(solution.demarche_ids_recommandantes)

    couverture = demarche.couverture(solution)
    couverture if couverture.last.positive?
  end
end
