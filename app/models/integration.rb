class Integration < ApplicationRecord
  include Brouillonnable
  include Rangeable

  has_paper_trail ignore: %i[brouillon]

  STATUT_EN_PRODUCTION = '✅ en production'.freeze
  STATUTS = ['💡 en prospection', '🚧 Intéressé si évolution', '⏳En attente de développement', '⚙️ en développement',
             '📦 en recette', STATUT_EN_PRODUCTION].freeze
  TYPE_DE_LISTE = { 'fournies' => 'expose', 'integrees' => 'consomme' }.freeze

  belongs_to :integratrice, class_name: 'Solution'
  belongs_to :integree, class_name: 'Solution'
  has_and_belongs_to_many :demarches, before_add: :ecarte_si_hors_regle

  enum :type_integration, %w[expose consomme].index_with(&:itself)
  normalizes :grist_id, with: ->(valeur) { valeur.presence }
  validates :grist_id, uniqueness: true, allow_nil: true
  validates :type_integration, presence: true
  validates :statut, inclusion: { in: STATUTS }, allow_blank: true
  validate { errors.add(:base, :solution_integree_elle_meme) if integratrice_id && integratrice_id == integree_id }
  validate { demarches_hors_regle.each { errors.add(:base, :demarche_hors_regle, nom: it.nom) } }

  scope :ajoutees, -> { where("integrations.brouillon->>'ajoutee' = '1'") }
  scope :parues, -> { where.not(id: Integration.unscoped.ajoutees) }
  scope :en_production, -> { parues.where(statut: STATUT_EN_PRODUCTION) }
  scope :portees_par, ->(solution) { where("integrations.brouillon->>'porteuse_id' = ?", solution.id.to_s) }
  scope :fournisseuses_des_api_integrees_par, lambda { |solution|
    expose.parues.where(integree_id: solution.integrations_comme_integratrice.consomme.parues.select(:integree_id)).where.not(integratrice: solution)
  }
  scope :sur_la_fiche_de, ->(solution) { parues.or(portees_par(solution)) }
  def self.ids_des_porteuses = where.not(brouillon: nil).select(Arel.sql("(brouillon->>'porteuse_id')::bigint"))

  attribute :retiree, :boolean, default: false

  def libelle = "#{integratrice&.libelle_admin} → #{integree&.libelle_admin} (#{type_libelle.downcase})"
  def noms_des_editeurs = integratrice.organisations.flat_map { [it.nom, it.nom_long] }.compact_blank
  def type_libelle = self.class.human_attribute_name("type_integration.#{type_integration}")

  def self.ransackable_associations(_auth_object = nil) = %w[integratrice integree]
  scope :par_libelle_admin_de, ->(cote) { joins(cote).merge(Solution.par_libelle_admin).order(:id) }

  def self.ordre_public = [arel_table[:ordre].asc.nulls_last, Arel.sql("COALESCE(NULLIF(BTRIM(solutions.datagouv_titre), ''), solutions.nom)")]
  scope :dans_l_ordre_public, -> { joins(:integree).order(ordre_public) }

  def deplacer_a(position) = expose? ? super : refuser_le_rangement
  def rangees = integratrice.integrations_comme_integratrice.expose.dans_l_ordre_public

  def passe_par_un_brouillon? = [integratrice, integree].compact.any?(&:visible?)
  def portee_par?(solution) = solution.present? && brouillon.to_h['porteuse_id'] == solution.id
  def telle_que_sur_la_fiche_de(solution) = portee_par?(solution) ? appliquer_brouillon : self
  def ajoutee_au_brouillon? = brouillon.to_h['ajoutee'] == '1'
  def retirer(fiche:) = passe_par_un_brouillon? && !ajoutee_au_brouillon? ? enregistrer({ 'retiree' => '1' }, fiche:) : destroy!
  def self.colonne_fixe(liste) = liste.to_s == 'integratrices' ? :integree : :integratrice
  def self.colonne_mobile(liste) = colonne_fixe(liste) == :integree ? :integratrice : :integree
  def solution_fixe(liste) = public_send(self.class.colonne_fixe(liste))
  def de_la_liste?(liste) = TYPE_DE_LISTE[liste.to_s].in?([nil, type_integration])

  def self.de_la_fiche(solution, liste)
    lignes = {
      fournies: solution.integrations_comme_integratrice.dans_l_ordre_public,
      integrees: solution.integrations_comme_integratrice.par_libelle_admin_de(:integree),
      integratrices: solution.integrations_comme_integree.par_libelle_admin_de(:integratrice)
    }.fetch(liste.to_sym).sur_la_fiche_de(solution).preload(colonne_mobile(liste))
    lignes.map { it.telle_que_sur_la_fiche_de(solution) }.select { it.de_la_liste?(liste) }
  end

  def ajouter(fiche:)
    self.brouillon = { 'ajoutee' => '1', 'porteuse_id' => porteuse_depuis(fiche).id, 'modifie_le' => Time.current } if passe_par_un_brouillon?
    save
  end

  def enregistrer(attributs, fiche:)
    attributs = attributs.to_h.stringify_keys
    return update(attributs) if ajoutee_au_brouillon?
    return ecrire_avec_le_brouillon(attributs) unless passe_par_un_brouillon?

    demarches = attributs.extract!('demarche_ids')
    transaction do
      ((demarches.empty? || update(demarches)) && enregistrer_dans_le_brouillon(attributs, fiche)) || raise(ActiveRecord::Rollback)
    end || false
  end

  def self.publier_ou_confier_celles_de(solution)
    refusee = portees_par(solution).find { !it.publier_ou_confier(solution) }
    return true unless refusee

    solution.errors.add(:base, :integration_refusee, libelle: refusee.libelle, erreurs: refusee.errors.full_messages.to_sentence)
    false
  end

  def publier_ou_confier(porteuse)
    autre = porteuse == integratrice ? integree : integratrice
    return update(brouillon: brouillon.merge('porteuse_id' => autre.id)) if !porteuse.visible? && autre.visible?

    publier_avec_la_porteuse
  end

  def abandonner_avec_la_porteuse! = ajoutee_au_brouillon? ? destroy! : abandonner_brouillon!

  def demarches_autorisees = Demarche.where(id: Recommandation.where(solution_id: integree_id).select(:demarche_id))
  def autorisee_pour?(demarche) = Recommandation.exists?(demarche:, solution_id: integree_id)
  def demarches_proposees = demarches_autorisees.or(Demarche.where(id: demarche_ids))

  protected

  def ranger_a(rang) = (update!(ordre: rang) unless ordre == rang)

  private

  def publier_avec_la_porteuse
    return destroy! if appliquer_brouillon.retiree?

    changed? ? avec_evenement('publication') { update(brouillon: nil) } : ecrire_le_brouillon(nil, 'publication')
  end

  def enregistrer_dans_le_brouillon(attributs, fiche)
    enregistrer_brouillon(attributs.merge('porteuse_id' => porteuse_depuis(fiche).id, 'modifie_le' => Time.current))
  end

  def sans_les_reperes(attributs) = super.except('porteuse_id', 'modifie_le', 'ajoutee')
  def ecrire_avec_le_brouillon(attributs) = update(sans_les_reperes(brouillon).merge(attributs, 'brouillon' => nil))

  def erreurs_bloquantes(attributs, _contexte) = copie_avec_le_brouillon(attributs).tap(&:validate).errors.objects

  def porteuse_depuis(fiche) = [integratrice, integree].find { portee_par?(it) } || [fiche, integratrice, integree].compact.find(&:visible?)

  def refuser_le_rangement
    errors.add(:base, :pas_fournie)
    false
  end

  def demarches_ecartees = @demarches_ecartees ||= []

  def demarches_hors_regle
    gardees = integree_id_changed? ? demarches.reject { autorisee_pour?(it) } : []
    demarches_ecartees | gardees
  end

  def ecarte_si_hors_regle(demarche)
    return if autorisee_pour?(demarche)

    demarches_ecartees << demarche
    throw :abort
  end
end
