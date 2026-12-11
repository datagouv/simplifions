require 'net/http'

class Solution < ApplicationRecord
  include Brouillonnable
  include MotsHistorises
  include IntegrationsBrouillonnables

  has_paper_trail ignore: %i[modifie_le brouillon]

  validates :nom, presence: true
  normalizes :grist_id, :slug, with: ->(valeur) { valeur.presence }
  validates :grist_id, :slug, uniqueness: true, allow_nil: true
  validates :slug, format: { with: FORMAT_SLUG, message: :format_slug }, allow_nil: true
  validates :slug, presence: true, if: -> { visible? && avec_page? }
  before_validation :tirer_le_slug_du_nom, if: -> { slug.blank? && nom.present? && avec_page? && (!visible_in_database || a_une_fiche_changed?(to: true)) }
  before_validation -> { assign_attributes(a_une_fiche_changed?(from: true) ? CHAMPS_DE_FICHE.index_with(nil) : { slug: nil }) }, unless: -> { avec_page? || slug_changed? || visible_in_database }
  after_validation :oublier_le_slug_tire_si_refus

  normalizes :site_internet, :url_demande_acces, with: lambda { |url|
    url = url.strip
    url = "https://#{url}" if url.match?(%r{\A[^\s/:@]+\.[^\s/:@]+(?:[/?#]\S*)?\z})
    url if url.match?(%r{\Ahttps?://}i)
  }
  normalizes :uid_datagouv, with: ->(uid) { uid.strip }
  validate :uid_datagouv_libre, on: :admin, if: -> { uid_datagouv.present? && uid_datagouv_changed? }
  CHAMPS_DE_FICHE = %i[slug site_internet url_demande_acces image legende_image description_courte permet ne_permet_pas].freeze
  validates(*CHAMPS_DE_FICHE, absence: true, unless: :avec_page?)
  validate -> { errors.add(:a_une_fiche, :fiche_publiee) }, on: :admin, if: -> { visible_in_database && a_une_fiche_changed?(from: true, to: false) }
  validate -> { errors.add(:categorie, :page_publique) unless categorie_possible?(categorie) }, on: :admin, if: :categorie_changed?

  has_one_attached :image
  TYPES_IMAGE = %w[image/png image/jpeg image/webp].freeze
  validate -> { errors.add(:image, :type_image) if attachment_changes['image'] && image.attached? && TYPES_IMAGE.exclude?(image.content_type) }

  DATAGOUV = %i[datagouv_titre datagouv_organisation datagouv_logo datagouv_organisation_badges datagouv_acces
                datagouv_acces_acteurs_publics].freeze
  before_save -> { assign_attributes(datagouv_vides) }, if: -> { uid_datagouv_changed? && uid_datagouv_was.present? }

  has_and_belongs_to_many :organisations, -> { order(:id) }
  has_and_belongs_to_many :vocabulaires, -> { ranges }
  has_and_belongs_to_many :types_acteurs, class_name: 'TypeActeur'
  has_many :recommandations, dependent: :destroy
  has_many :demarches_recommandantes, -> { distinct }, through: :recommandations, source: :demarche

  has_many :integrations_comme_integratrice, class_name: 'Integration', foreign_key: :integratrice_id,
    inverse_of: :integratrice, dependent: :destroy
  has_many :integrations_comme_integree, class_name: 'Integration', foreign_key: :integree_id,
    inverse_of: :integree, dependent: :destroy
  has_many :integratrices, -> { distinct }, through: :integrations_comme_integree
  has_many :integrations_qu_elle_expose, -> { expose.parues }, class_name: 'Integration', foreign_key: :integratrice_id,
    inverse_of: :integratrice
  has_many :exposees, through: :integrations_qu_elle_expose, source: :integree
  has_many :integrations_de_ses_api, -> { consomme.parues }, through: :exposees, source: :integrations_comme_integree
  has_many :consommees, -> { merge(Integration.consomme.en_production) },
    through: :integrations_comme_integratrice, source: :integree

  CATEGORIES_DE_DONNEES = %w[api base_de_donnees].freeze
  HORS_FICHES = [*CATEGORIES_DE_DONNEES, 'systeme_source'].freeze
  CATEGORIES_SANS_PAGE = (HORS_FICHES - %w[api]).freeze
  enum :categorie,
    %w[brique_logicielle api base_de_donnees site_de_consultation logiciel_metier_cle_en_main systeme_source].index_with(&:itself),
    prefix: true
  validate { errors.add(:base, :systeme_source_publie) if categorie_systeme_source? && visible? }

  scope :visibles, -> { where(visible: true) }
  scope :sur_datagouv, -> { where.not(uid_datagouv: [nil, '']) }
  scope :fiches, -> { where(categorie: [nil, *categories.keys - HORS_FICHES]) }
  scope :avec_page, -> { fiches.or(categorie_api.where(a_une_fiche: true)) }
  scope :franceconnectees, -> { visibles.categorie_api.where(france_connectee: true).sur_datagouv.includes(:organisations).order(:id) }
  def chapo = description_courte.to_s.lines.first&.strip
  def usagers = vocabulaires.select(&:categorie_usager?).map(&:nom)
  def types_solution = vocabulaires.select(&:categorie_type_solution?).map(&:nom)
  def type_api? = vocabulaires.any? { it.categorie_type_solution? && it.slug == 'api' }
  def acteurs = types_acteurs.map(&:nom).sort

  scope :recherche, ->(q) { chaque_mot_dans("unaccent(concat_ws(' ', nom, description_courte)) ILIKE unaccent(:motif)", q) }
  def self.ransackable_attributes(_auth_object = nil) = %w[nom visible]
  def self.ransackable_scopes(_auth_object = nil) = %w[recherche en_brouillon]

  TRIS = { '-created' => { cree_le: :desc }, '-last_modified' => { modifie_le: :desc } }.freeze

  scope :pour_vocabulaire, ->(slugs) { where(id: Solution.joins(:vocabulaires).where(vocabulaires: { slug: slugs.to_s.split(',') })) if slugs.present? }
  scope :pour_categorie, ->(slugs) { where(categorie: Vocabulaire.categorie_solution.where(slug: slugs.to_s.split(',')).pluck(:nature).then { it.include?('brique_logicielle') ? [*it, 'api'] : it }) if slugs.present? }
  scope :pour_acteur, ->(slugs) { where(id: Solution.joins(:types_acteurs).where('types_acteurs.slugs && ARRAY[?]::varchar[]', slugs.to_s.split(','))) if slugs.present? }

  def self.catalogue(params)
    visibles.avec_page.pour_vocabulaire(params['target-users']).pour_vocabulaire(params['types-de-simplification'])
      .pour_categorie(params['categorie-de-solution']).pour_acteur(params['fournisseurs-de-service'])
      .recherche(params['q']).order(TRIS.fetch(params['sort'], {})).order(:id)
  end

  def enregistrer(attributs, contexte: nil)
    return super unless visible? && attributs.to_h.stringify_keys.values_at('visible', 'a_une_fiche') == %w[0 0]

    transaction { (update(visible: false) && super) || raise(ActiveRecord::Rollback) } || false
  end

  def fiche? = HORS_FICHES.exclude?(categorie)
  def avec_page? = fiche? || (categorie_api? && a_une_fiche?)
  def redistributrice_possible? = CATEGORIES_DE_DONNEES.include?(categorie)
  def peut_relier_en?(type_integration) = type_integration.to_s == 'redistribue' ? redistributrice_possible? : fiche?
  def peut_etre_reliee_en?(type_integration) = type_integration.to_s == 'consomme' || !fiche?
  def integre?(solution) = integrations_comme_integratrice.consomme.exists?(integree: solution)
  def page_publique? = visible? && slug.present?

  def champ_masque?(champ)
    hors_de_sa_categorie = champ == :uid_datagouv ? fiche? : !avec_page?
    hors_de_sa_categorie && public_send(champ).blank? &&
      (categorie_changed? || (!will_save_change_to_attribute?(champ) && !attachment_changes.key?(champ.to_s)))
  end

  def categorie_possible?(nouvelle)
    !(visible_in_database && HORS_FICHES.exclude?(categorie_in_database) && HORS_FICHES.include?(nouvelle))
  end

  def champs_effaces_par(nouvelle)
    return [] if nouvelle == categorie || HORS_FICHES.exclude?(nouvelle)

    fiche? ? CHAMPS_DE_FICHE : %i[uid_datagouv]
  end

  def changement_de_categorie(nouvelle)
    return {} unless self.class.categories.key?(nouvelle)

    telle_qu_affichee = brouillon? ? self.class.find(id).appliquer_brouillon : self
    telle_qu_affichee.champs_effaces_par(nouvelle).index_with(nil).merge(categorie: nouvelle)
  end

  scope :de_la_categorie, ->(categorie) { categories.key?(categorie) || categorie == 'sans_categorie' ? where(categorie: categories[categorie]) : all }
  scope :par_libelle_admin, -> { order(:nom, :categorie) }
  scope :recommandables, ->(deja) { where(categorie: CATEGORIES_DE_DONNEES).or(where(id: Vocabulaire.categorie_type_solution.where(slug: 'api').joins(:solutions).select('solutions.id'))).or(where(id: deja)) }
  def self.choix_admin = par_libelle_admin.map { [it.libelle_admin, it.id] }
  def libelle_admin = categorie ? "#{nom} (#{Vocabulaire.nom_de(categorie)})" : nom

  def privee? = avec_page? && (fiche? || organisations.any?) && organisations.none?(&:publique?)

  def fournies = [self, *exposees]

  def donnees_affichees = { integrees: consommees, fournies: categorie_api? ? [self] : exposees }.find { |_, apis| apis.any? { it.visible? && it.uid_datagouv.present? } }&.first

  def api_fournies_dans_l_ordre = categorie_api? ? Solution.where(id:) : exposees.order(Integration.ordre_public)

  def donnees_par_les_briques = consommees.categorie_brique_logicielle.includes(:organisations).order(:nom).index_with { donnees_obtenues_par(it) }.compact_blank

  def donnees_obtenues_par(brique)
    Solution.where(id: obtenues_par(brique, Set[id])).visibles.sur_datagouv.includes(:organisations).order(:nom).to_a
  end

  def nombres_d_integrations
    listes = fiche? ? %i[fournies integrees] : %i[fournisseuses]
    listes.index_with { Integration.de_la_fiche(self, it).size }.merge(
      solutions_integrees: (nombre_de_solutions_integrees if fiche?),
      integratrices: Integration.de_la_fiche(self, :integratrices).size + integrations_de_ses_api.distinct.count
    ).compact
  end

  def nombre_de_solutions_integrees = Integration.de_la_fiche(self, :solutions).size + Integration.fournisseuses_des_api_integrees_par(self).count

  def integratrices_visibles = Solution.visibles.where(id: Integration.en_production.where(integree: fournies).select(:integratrice_id))

  def nb_donnees_integrees
    @nb_donnees_integrees ||= Integration.consomme.en_production.where(integratrice: integratrices_visibles).group(:integratrice_id).count
  end

  CATEGORIES_INTEGRATRICES = %w[logiciel_metier_cle_en_main brique_logicielle site_de_consultation].freeze

  def integratrices_par_categorie
    nb_donnees = nb_donnees_integrees
    integratrices_visibles.includes(:organisations, :vocabulaires)
      .sort_by { |integratrice| [-nb_donnees.fetch(integratrice.id, 0), integratrice.nom] }
      .group_by(&:categorie).slice(*CATEGORIES_INTEGRATRICES)
  end

  def noms_du_fournisseur = [datagouv_organisation, *organisations.flat_map { [it.nom, it.nom_long] }].compact_blank

  def producteur = datagouv_organisation.presence || organisations.first&.then { |orga| orga.nom_long.presence || orga.nom }

  def organisation_de_datagouv = (Organisation.du_nom(datagouv_organisation).order(:id).first if datagouv_organisation.present?)

  def lien_datagouv = "https://www.data.gouv.fr/fr/#{categorie_base_de_donnees? ? 'datasets' : 'dataservices'}/#{uid_datagouv}"

  def nouvel_identifiant_datagouv? = saved_change_to_uid_datagouv? && uid_datagouv.present?

  def self.rafraichir_datagouv = sur_datagouv.filter_map(&:rafraichir_datagouv!)

  def rafraichir_datagouv!
    PaperTrail.request(whodunnit: 'data.gouv') do
      response = reprendre_datagouv
      save! if changed?
      "#{uid_datagouv} — HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    end
  rescue StandardError => e
    "#{uid_datagouv} — #{e.class} — #{e.message}"
  end

  def reprendre_datagouv
    response = fiche_datagouv
    assign_attributes(datagouv_vides) if response.is_a?(Net::HTTPNotFound) || response.is_a?(Net::HTTPGone)
    assign_attributes(attributs_datagouv(JSON.parse(response.body))) if response.is_a?(Net::HTTPSuccess)
    response
  end

  def couvertures
    listees = integratrices_visibles.ids
    demarches_attendant_ses_donnees.each_with_object({}) do |demarche, couvertures|
      Recommandation.new(demarche:, solution: self).couvertures.slice(*listees).each { |integratrice_id, couverture| (couvertures[integratrice_id] ||= {})[demarche] = couverture }
    end
  end

  def demarches_attendant_ses_donnees = Demarche.visibles.where(id: (fiche? ? Recommandation.niveau_1 : Recommandation).parues.where(solution: fournies).select(:demarche_id)).order(:id)

  def demarche_ids_recommandantes = @demarche_ids_recommandantes ||= recommandations.visibles.order(:id).pluck(:demarche_id)

  def ordre_des_demarches = @ordre_des_demarches ||= demarche_ids_recommandantes + demarche_ids_integres
  def demarches_simplifiables = Demarche.visibles.where(id: ordre_des_demarches).includes(:vocabulaires, :types_acteurs).sort_by { ordre_des_demarches.index(it.id) }

  private

  def uid_datagouv_libre
    autre = Solution.where.not(id:).find_by(uid_datagouv:)
    errors.add(:uid_datagouv, :deja_utilise, fiche: autre.libelle_admin) if autre
  end

  def fiche_datagouv
    endpoint = categorie_base_de_donnees? ? '2/datasets' : '1/dataservices'
    uri = URI("https://www.data.gouv.fr/api/#{endpoint}/#{ERB::Util.url_encode(uid_datagouv)}/")
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 30) { |http| http.get(uri.request_uri) }
  end

  def attributs_datagouv(fiche)
    acteurs_publics = fiche['access_audiences'].to_a.find { |audience| audience['role'] == 'local_authority_and_administration' }
    { datagouv_titre: fiche['title'], datagouv_acces: fiche['access_type'],
      datagouv_acces_acteurs_publics: acteurs_publics&.dig('condition') }.merge(attributs_producteur(fiche))
  end

  def attributs_producteur(fiche)
    producteur = fiche['organization'] || fiche['owner'] || {}
    {
      datagouv_organisation: producteur['name'] || producteur.values_at('first_name', 'last_name').join(' ').presence,
      datagouv_logo: producteur['logo_thumbnail'] || producteur['avatar_thumbnail'],
      datagouv_organisation_badges: producteur['badges'].to_a.filter_map { |badge| badge['kind'] }
    }
  end

  def datagouv_vides = DATAGOUV.index_with(nil).merge(datagouv_organisation_badges: [])

  def obtenues_par(brique, vues)
    return [] unless vues.add?(brique.id)

    brique.consommees.flat_map { it.categorie_brique_logicielle? ? obtenues_par(it, vues) : [it.id] }
  end

  def demarche_ids_integres
    Recommandation.visibles.where(demarche_id: demarches_cochees_pour_elle_ou_ses_briques).order(:id).includes(:demarche, solution: :exposees)
      .filter_map { |recommandation| recommandation.demarche_id if recommandation.integratrices.exists?(id) }
  end

  def demarches_cochees_pour_elle_ou_ses_briques
    Integration.joins(:demarches).where(integratrice: [self, *consommees.categorie_brique_logicielle]).select('demarches.id')
  end
end
