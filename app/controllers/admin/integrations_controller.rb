class Admin::IntegrationsController < Admin::BaseController
  before_action :set_integration, only: %i[edit update destroy position demarches donnees_utiles]
  before_action :lire_la_liste, only: %i[create update]
  helper_method :solution_de_la_fiche

  def index
    @integrations = paginer(Integration.rechercher(params[:q], :integratrice_nom_sans_accent_cont, :integree_nom_sans_accent_cont).includes(:integratrice, :integree).order(:id))
  end

  def new
    @integration = Integration.new(integratrice_id: params[:integratrice_id])
  end

  def edit
    @integration.appliquer_brouillon
  end

  def create
    @integration = Integration.new(integration_params)
    enregistrer_puis_repondre(:new, @integration.ajouter(fiche: solution_de_la_fiche))
  end

  def update
    enregistrer_puis_repondre(:edit, @integration.enregistrer(integration_params, fiche: solution_de_la_fiche))
  end

  def destroy
    @liste = liste_de(params[:liste])
    retiree = @integration.retirer(fiche: solution_de_la_fiche)
    return enregistrer_puis_repondre(:edit, retiree) unless @integration.destroyed?
    return render :destroy, formats: :turbo_stream if params[:ligne]

    redirect_to admin_integrations_path, notice: t('admin.supprime', nom: nom_de(@integration)), status: :see_other
  end

  def demarches
    @liste = liste_de(params[:liste]) || :integrees
    @integration = @integration.telle_que_sur_la_fiche_de(solution_de_la_fiche)
    respond_to do |format|
      format.turbo_stream { render :demarches }
      format.html { redirect_to edit_admin_integration_path(@integration), status: :see_other }
    end
  end

  def donnees_utiles
    @liste = liste_de(params[:liste]) || :fournies
    @demarches_au_brouillon = Recommandation.rendre_utile(@integration, demarches_voulues)
    @integration.errors.add(:base, :donnees_utiles_refusees) unless @demarches_au_brouillon
    enregistrer_puis_repondre(:edit, @demarches_au_brouillon)
  end

  def position
    @deplacee = deplacer
    respond_to do |format|
      format.turbo_stream { render :position, status: @deplacee ? :ok : :unprocessable_content }
      format.html { redirect_to edit_admin_solution_path(@integration.integratrice, onglet: 'api-fournies'), flash: message_de_deplacement }
    end
  end

  private

  def demarches_voulues = Array(params[:demarche_ids]).compact_blank.map(&:to_i)

  def deplacer = params[:sens] ? @integration.deplacer_d_un_rang(params[:sens]) : @integration.deplacer_a(params.expect(:position).to_i)

  def message_de_deplacement
    return { notice: t('admin.deplacee', nom: nom_de(@integration), position: @integration.ordre) } if @deplacee

    { alert: t('admin.non_deplacee', erreurs: @integration.errors.full_messages.to_sentence) }
  end

  def liste_de(valeur) = valeur.presence_in(%w[fournies fournisseuses integrees solutions integratrices sources redistributrices])&.to_sym
  def lire_la_liste = (@liste = liste_de(params.expect(:liste)) || :integrees if params[:ligne])

  def solution_de_la_fiche = (@solution_de_la_fiche ||= @integration.fiche_de(@liste, params[:fiche]) if @liste)

  def enregistrer_puis_repondre(page, enregistree)
    if params[:ligne]
      @affichee = (@liste ? Integration.de_la_fiche(solution_de_la_fiche, @liste).find { it.id == @integration.id } : @integration) if enregistree
      render :ligne, formats: :turbo_stream, status: enregistree ? :ok : :unprocessable_content
    elsif enregistree
      redirige_vers_la_fiche(@integration)
    else
      render page, status: :unprocessable_content
    end
  end

  def set_integration
    @integration = Integration.find(params.expect(:id))
  end

  def integration_params
    params.expect(integration: [:integratrice_id, :integree_id, :type_integration, :statut, :retiree, { demarche_ids: [] }]).merge(type_de_la_liste)
  end

  def type_de_la_liste = { type_integration: Integration::TYPE_DE_LISTE[params[:liste]] }.compact
end
