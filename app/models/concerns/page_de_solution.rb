module PageDeSolution
  extend ActiveSupport::Concern

  CHAMPS_DE_FICHE = %i[slug ordre site_internet url_demande_acces image legende_image description_courte permet ne_permet_pas].freeze

  included do
    validates :slug, presence: true, if: -> { visible? && avec_page? }
    before_validation :tirer_le_slug_du_nom, if: -> { slug.blank? && nom.present? && avec_page? && (!visible_in_database || a_une_fiche_changed?(to: true)) }
    before_validation -> { assign_attributes(a_une_fiche_changed?(from: true) ? CHAMPS_DE_FICHE.index_with(nil) : { slug: nil }) }, unless: -> { avec_page? || slug_changed? || visible_in_database }
    after_validation :oublier_le_slug_tire_si_refus

    validates(*CHAMPS_DE_FICHE, absence: true, unless: :avec_page?)
    validate -> { errors.add(:a_une_fiche, :fiche_publiee) }, on: :admin, if: -> { visible_in_database && a_une_fiche_changed?(from: true, to: false) }
    validate -> { errors.add(:base, :api_privee_recommandee, count: recommandations.count) }, on: :admin, if: -> { categorie_api? && privee? && recommandations.exists? }
    validate -> { refus_de_categorie(categorie)&.then { errors.add(:categorie, it) } }, on: :admin, if: :categorie_changed?

    scope :avec_page, -> { fiches.or(categorie_api.where(a_une_fiche: true)) }
  end

  def avec_page? = fiche? || (categorie_api? && a_une_fiche?)

  def enregistrer(attributs, contexte: nil)
    attributs = attributs.to_h.stringify_keys
    return super unless retrait_de_la_page?(attributs)

    retiree = transaction { (super(attributs.except('a_une_fiche'), contexte:) && retirer_la_page) || raise(ActiveRecord::Rollback) }
    self.a_une_fiche = false unless retiree
    retiree || false
  end

  def champ_masque?(champ)
    hors_de_sa_categorie = champ == :uid_datagouv ? fiche? : !avec_page?
    hors_de_sa_categorie && public_send(champ).blank? &&
      (categorie_changed? || (!will_save_change_to_attribute?(champ) && !attachment_changes.key?(champ.to_s)))
  end

  def refus_de_categorie(nouvelle)
    return :liee_a_des_solutions if Solution::HORS_FICHES.include?(nouvelle) && Solution::HORS_FICHES.exclude?(categorie_in_database) && integrations_comme_integratrice.exists?

    :page_publique if Solution::CATEGORIES_SANS_PAGE.include?(nouvelle) && visible_in_database && avec_page_en_base?
  end

  def categorie_possible?(nouvelle) = refus_de_categorie(nouvelle).nil?
  def avec_page_en_base? = Solution::HORS_FICHES.exclude?(categorie_in_database) || (categorie_in_database == 'api' && a_une_fiche_in_database)

  def champs_effaces_par(nouvelle)
    return [] if nouvelle == categorie || Solution::HORS_FICHES.exclude?(nouvelle) || (nouvelle == 'api' && fiche?)

    [*(CHAMPS_DE_FICHE if avec_page?), *(%i[uid_datagouv] unless fiche?)]
  end

  def changement_de_categorie(nouvelle)
    return {} unless self.class.categories.key?(nouvelle)

    telle_qu_affichee = brouillon? ? self.class.find(id).appliquer_brouillon : self
    telle_qu_affichee.champs_effaces_par(nouvelle).index_with(nil).merge(categorie: nouvelle, **telle_qu_affichee.case_de_page_en(nouvelle))
  end

  def case_de_page_en(nouvelle)
    cochee = nouvelle == 'api' ? avec_page? : Solution::HORS_FICHES.exclude?(nouvelle) && a_une_fiche?
    cochee == a_une_fiche? ? {} : { a_une_fiche: cochee }
  end

  private

  def retrait_de_la_page?(attributs) = visible? && avec_page? && attributs.values_at('visible', 'a_une_fiche') == %w[0 0]

  def retirer_la_page
    champs_de_page = ['a_une_fiche', *CHAMPS_DE_FICHE.map(&:to_s)]
    retires = brouillon.to_h.slice(*champs_de_page)
    reste = brouillon&.except(*champs_de_page)
    return false unless update(a_une_fiche: false, brouillon: (reste if reste && champs_du_brouillon(reste).any?))

    purger_les_fichiers(retires)
    true
  end
end
