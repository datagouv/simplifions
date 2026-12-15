class Admin::OrganisationsController < Admin::BaseController
  before_action :set_organisation, only: %i[edit update destroy]

  def index
    @organisations = Organisation.rechercher(params[:q], :nom_sans_accent_cont).order(:id)
  end

  def new
    @organisation = Organisation.new
  end

  def edit; end

  def create
    @organisation = Organisation.new
    enregistree = @organisation.enregistrer(organisation_params)
    return render :sur_place, formats: :turbo_stream, status: enregistree ? :ok : :unprocessable_content if params[:sur_place]

    if enregistree
      redirige_vers_la_fiche(@organisation)
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @organisation.enregistrer(organisation_params)
      redirige_vers_la_fiche(@organisation)
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    return render :edit, status: :unprocessable_content unless @organisation.destroy

    redirect_to admin_organisations_path, notice: t('admin.supprime', nom: nom_de(@organisation)), status: :see_other
  end

  private

  def set_organisation
    @organisation = Organisation.find(params.expect(:id))
  end

  def organisation_params
    params.expect(organisation: [:nom, :nom_long, :public_ou_prive, :type_organisation_privee, :site_internet, { solution_ids: [] }])
  end
end
