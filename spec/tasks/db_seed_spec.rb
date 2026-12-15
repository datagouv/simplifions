require 'rails_helper'

RSpec.describe 'rails db:seed' do
  it 'donne une seule fois, même à la seconde installation, les catégories de solution sans fiche Grist et les types de solution' do
    Vocabulaire.where(categorie: %w[solution type_solution]).delete_all

    2.times { Rails.application.load_seed }

    expect(Vocabulaire.categorie_solution.pluck(:nom, :slug, :nature)).to contain_exactly(
      %w[API api api], ['Jeu de données', 'jeu-de-donnees', 'base_de_donnees'],
      ['Système d’information source', 'systeme-d-information-source', 'systeme_source']
    )
    expect(Vocabulaire.categorie_type_solution.pluck(:nom, :slug)).to contain_exactly(
      ['Portail usagers', 'portail-usagers'], ['Portail agent', 'portail-agent'], ['Profil acheteur', 'profil-acheteur'],
      %w[API api], ['Formulaire en ligne', 'formulaire-en-ligne'], ['Base de tiers', 'base-de-tiers'],
      ["Service d'authentification", 'service-d-authentification'], ["Hub d'échange", 'hub-d-echange'],
      ['Annuaire en ligne', 'annuaire-en-ligne']
    )
  end

  it 'ne double pas, aux seeds relancés, un type de solution dont le slug a changé dans l’admin' do
    Vocabulaire.categorie_type_solution.delete_all
    Rails.application.load_seed
    Vocabulaire.find_by!(categorie: 'type_solution', slug: 'portail-agent').update!(slug: 'portail-agents')

    Rails.application.load_seed

    expect(Vocabulaire.categorie_type_solution.where(nom: 'Portail agent').pluck(:slug)).to eq(['portail-agents'])
  end
end
