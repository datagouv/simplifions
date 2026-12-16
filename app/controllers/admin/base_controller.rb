class Admin::BaseController < ApplicationController
  default_form_builder DsfrFormBuilder
  before_action :authenticate_admin!
  before_action :set_paper_trail_whodunnit
  helper_method :filtres_de_la_liste, :modele, :en_base, :nom_en_base, :nom_de, :fil_d_ariane, :message_d_enregistrement, :vues_recemment

  CRITERES_D_ETAT = { 'publiees' => { visible_true: 1 }, 'masquees' => { visible_false: 1 }, 'brouillons' => { en_brouillon: true } }.freeze
  NOMBRE_DE_VUES_RECEMMENT = 5

  def abandonner_brouillon
    en_base.abandonner_brouillon!
    redirect_to polymorphic_path([:edit, :admin, en_base]), notice: t('admin.brouillon_abandonne', nom: nom_en_base), status: :see_other
  end

  def previsualisation
    instance_variable_set(:"@#{modele.model_name.element}", en_base.previsualiser)
    response.headers['X-Robots-Tag'] = 'noindex'
    render 'admin/previsualisation'
  end

  private

  def paginer(liste) = super(liste, 50)

  def filtres_de_la_liste(source = params) = source.slice(:q, :etat, :categorie_filtree, :usagers).permit(:q, :etat, :categorie_filtree, usagers: []).to_h.compact_blank.symbolize_keys

  def liste(relation) = relation.ransack(recherche: params[:q].to_s, **CRITERES_D_ETAT.fetch(params[:etat].to_s, {})).result

  def user_for_paper_trail = current_admin.id

  def noter_la_visite
    vues = session[:vues_recemment].to_h
    session[:vues_recemment] = vues.merge(modele.name => [en_base.id, *vues[modele.name]].uniq.first(NOMBRE_DE_VUES_RECEMMENT))
  end

  def vues_recemment
    ids = session[:vues_recemment].to_h.fetch(modele.name, [])
    modele.where(id: ids).in_order_of(:id, ids)
  end

  def redirige_vers_la_fiche(ligne)
    redirect_to polymorphic_path(helpers.fiche_admin(ligne), onglet: params[:onglet].presence, **filtres_de_la_liste), notice: message_d_enregistrement(ligne), status: :see_other
  end

  def message_d_enregistrement(ligne)
    cle = ligne.try(:brouillon?) && ligne.passe_par_un_brouillon? ? 'admin.brouillon_enregistre' : 'admin.enregistre'
    t(cle, nom: nom_de(ligne))
  end

  def fil_d_ariane
    fil = [['Administration', admin_root_path]]
    return fil if controller_name == 'dashboard'

    fil << [modele.model_name.human(count: 2), url_for(action: :index, only_path: true)]
    fil << [nom_en_base || 'Nouvelle ligne', nil] unless action_name == 'index'
    fil
  end

  def modele = controller_name.classify.constantize

  def en_base = (@en_base ||= modele.find(params.expect(:id)) if params.key?(:id))

  def nom_en_base = en_base && nom_de(en_base)

  def nom_de(ligne)
    return ligne.libelle_admin if ligne.respond_to?(:libelle_admin)

    ligne.respond_to?(:nom) ? ligne.nom : ligne.libelle
  end
end
