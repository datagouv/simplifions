class DemarchesController < ApplicationController
  def index
    @filtres = filtres_catalogue
    @catalogue = paginer(Demarche.catalogue(@filtres).includes(:vocabulaires, :types_acteurs), 20)
    @guide = guide_du_catalogue
  end

  def show
    @demarche = Demarche.visibles.find_by!(slug: params.expect(:slug))
  end

  def donnees_integrees
    response.headers['X-Robots-Tag'] = 'noindex'
    @demarche = Demarche.visibles.find_by!(slug: params.expect(:slug))
    @recommandation, @solution = @demarche.fenetre_de_donnees_integrees(params[:recommandation].presence, params.expect(:solution_id))
    render layout: false
  rescue ActiveRecord::RecordNotFound
    render :donnees_introuvables, layout: false, status: :not_found
  end
end
