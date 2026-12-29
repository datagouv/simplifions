Rails.application.routes.draw do
  post "/rails/active_storage/direct_uploads", to: ->(_env) { [404, {}, []] }
  get "up" => "rails/health#show", as: :rails_health_check

  mount ActiveStorageDB::Engine => "/active_storage_db"

  devise_for :admins, path: "admin", path_names: { sign_in: "connexion", sign_out: "deconnexion" }
  namespace :admin do
    root "dashboard#index"
    resource :rafraichissement, only: :create
    resources :demarches, :solutions, :recommandations, except: :show do
      patch :abandonner_brouillon, on: :member
    end
    resources :demarches, :solutions, only: [] do
      get :previsualisation, on: :member
    end
    resources :solutions, only: [] do
      get :apercu_datagouv, on: :collection
    end
    resources :integrations, :organisations, except: :show
    resources :integrations, :recommandations, :vocabulaires, only: [] do
      patch :position, on: :member
    end
    resources :integrations, only: [] do
      get :demarches, on: :member
      patch :donnees_utiles, on: :member
    end
    resources :types_acteurs, :vocabulaires
    get "historique/:type/:id" => "historiques#show", as: :historique
  end

  root "pages#home"
  get "about" => "pages#about"
  get "doctrine-referencement-demarches" => "pages#doctrine_demarches"
  get "doctrine-referencement-solutions" => "pages#doctrine_solutions"
  get "niveaux-simplification" => "pages#niveaux_simplification"
  get "terms" => "pages#terms"
  get "accessibility" => "pages#accessibility"
  get "contact(/:besoin)" => "pages#contact", as: :contact
  get "sitemap" => "pages#sitemap"
  post "infolettre" => "infolettres#create", as: :infolettre
  get "infolettre/confirmee" => "infolettres#confirmee", as: :infolettre_confirmee

  get "articles" => "articles#index", as: :articles
  get "articles/:slug" => "articles#show", as: :article

  get "demarches" => "demarches#index", as: :demarches
  get "demarches/:slug" => "demarches#show", as: :demarche
  get "demarches/:slug/donnees-integrees/:solution_id" => "demarches#donnees_integrees", as: :donnees_integrees_demarche
  get "solutions" => "solutions#index", as: :solutions
  get "solutions/:slug" => "solutions#show", as: :solution
  get "doctrine-referencement-cas-usages", to: redirect(path: "/doctrine-referencement-demarches", status: 301)
  get "cas-d-usages", to: redirect(path: "/demarches", status: 301)
  # Anciennes URLs des cas d'usage, conservées pour ne pas casser les 28 liens publiés.
  # Le topic suivi-des-tiers-aides a été renommé côté data.gouv : son ancien slug publié
  # doit rediriger vers le nouveau, avant la règle générique qui préserve le slug.
  get "cas-d-usages/aides-publiques-personnes-morales-et-entreprises-individuelles-suivi-des-tiers-aides",
    to: redirect("/demarches/aides-publiques-entreprises-et-associations-suivi-des-tiers-aides", status: 301)
  get "cas-d-usages/:slug", to: redirect("/demarches/%{slug}", status: 301)

  # Anciennes URLs à plat des articles, conservées pour ne pas casser les liens externes
  %w[
    qu-est-ce-qu-une-api
    apis-franceconnectees
    guide-base-petites-collectivites
    prerequis-et-etapes-integration-api
    vos-interlocuteurs-selon-le-type-d-api
    anticiper-le-parcours-usager-avant-d-integrer-vos-api
  ].each do |slug|
    get slug, to: redirect("/articles/#{slug}", status: 301)
  end
end
