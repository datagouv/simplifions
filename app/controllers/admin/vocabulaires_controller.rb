class Admin::VocabulairesController < Admin::BaseController
  before_action :set_vocabulaire, only: %i[show edit update destroy position]

  def index
    @vocabulaires = Vocabulaire.rechercher(params[:q], :nom_sans_accent_cont).includes(:demarches, :solutions).ranges
  end

  def show; end

  def new
    @vocabulaire = Vocabulaire.new(categorie: params[:categorie].to_s.presence_in(Vocabulaire.categories.keys))
  end

  def edit; end

  def create
    @vocabulaire = Vocabulaire.new(vocabulaire_params)
    if @vocabulaire.save
      redirige_vers_la_fiche(@vocabulaire)
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @vocabulaire.update(vocabulaire_params) && @vocabulaire.placer_en(params.dig(:vocabulaire, :position))
      redirige_vers_la_fiche(@vocabulaire)
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    return render :edit, status: :unprocessable_content unless @vocabulaire.destroy

    redirect_to admin_vocabulaires_path, notice: t('admin.supprime', nom: nom_de(@vocabulaire)), status: :see_other
  end

  def position
    @deplace = deplacer
    respond_to do |format|
      format.turbo_stream { render :position, status: @deplace ? :ok : :unprocessable_content }
      format.html { redirect_to admin_vocabulaires_path(anchor: "categorie-#{@vocabulaire.categorie}"), flash: message_de_deplacement }
    end
  end

  private

  def deplacer = @vocabulaire.deplacer_a(params.expect(:position).to_i)

  def message_de_deplacement
    return { notice: t('admin.vocabulaires.deplace', nom: @vocabulaire.nom, position: @vocabulaire.rang) } if @deplace

    { alert: t('admin.vocabulaires.non_deplace', erreurs: @vocabulaire.errors.full_messages.to_sentence) }
  end

  def set_vocabulaire
    @vocabulaire = Vocabulaire.find(params.expect(:id))
  end

  def vocabulaire_params
    params.expect(vocabulaire: [:nom, :slug, :categorie, { demarche_ids: [], solution_ids: [] }])
  end
end
