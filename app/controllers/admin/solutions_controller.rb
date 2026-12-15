class Admin::SolutionsController < Admin::BaseController
  before_action :set_solution, only: %i[edit update destroy]
  before_action :noter_la_visite, only: :edit
  before_action :charger_la_liste, only: %i[index new edit create update]

  def index; end

  def new
    @solution = Solution.new(categorie: params.fetch(:categorie, nil).presence_in(Solution.categories.keys))
  end

  def edit
    @solution.appliquer_brouillon
  end

  def create
    @solution = Solution.new(solution_params.merge(%i[cree_le modifie_le].index_with(Time.current)))
    @solution.assign_attributes(changement_de_categorie)
    if @solution.save(context: :admin)
      @solution.rafraichir_datagouv! if @solution.nouvel_identifiant_datagouv?
      redirige_vers_la_fiche(@solution)
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    retrait = params.dig(:solution, :retirer_image) == '1' ? { image: nil } : {}
    if @solution.enregistrer(solution_params.merge(modifie_le: Time.current, **retrait, **changement_de_categorie), contexte: :admin)
      @solution.rafraichir_datagouv! if @solution.nouvel_identifiant_datagouv?
      annoncer_les_utiles_retirees
      redirige_vers_la_fiche(@solution)
    else
      render :edit, status: :unprocessable_content
    end
  end

  def apercu_datagouv
    apercu = Solution.new(uid_datagouv: params[:uid], categorie: params.fetch(:categorie, nil).presence_in(Solution.categories.keys))
    reprendre_sans_erreur(apercu) if apercu.uid_datagouv.present?
    request.session_options[:skip] = true
    render partial: 'repris_datagouv', locals: { solution: apercu, a_recharger: false }
  end

  def destroy
    @solution.destroy!
    annoncer_les_utiles_retirees
    redirect_to admin_solutions_path, notice: t('admin.supprime', nom: nom_de(@solution)), status: :see_other
  end

  private

  def annoncer_les_utiles_retirees = (flash[:utiles_retirees] = @solution.utiles_retirees.presence)

  def charger_la_liste
    @solutions = liste(Solution).de_la_categorie(params[:categorie_filtree]).par_libelle_admin
    @en_brouillon = Solution.en_brouillon.ids.to_set
  end

  def changement_de_categorie
    @solution.changement_de_categorie(params[:changer_de_categorie] ? params[:nouvelle_categorie] : solution_params[:categorie])
  end

  def reprendre_sans_erreur(apercu)
    apercu.reprendre_datagouv
  rescue StandardError
    nil
  end

  def set_solution
    @solution = Solution.find(params.expect(:id))
  end

  def solution_params
    params.expect(solution: [:nom, :titre_seo, :categorie, :slug, :ordre, :description_courte, :permet, :ne_permet_pas, :image, :legende_image, :site_internet, :url_demande_acces, :uid_datagouv, :france_connectee, :a_une_fiche, :visible, { organisation_ids: [], vocabulaire_ids: [], type_acteur_ids: [] }])
  end
end
