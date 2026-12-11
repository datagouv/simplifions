class Integration < ApplicationRecord
  include Brouillonnable
  include Rangeable

  has_paper_trail ignore: %i[brouillon]

  STATUT_EN_PRODUCTION = '✅ en production'.freeze
  STATUTS = ['💡 en prospection', '🚧 Intéressé si évolution', '⏳En attente de développement', '⚙️ en développement', '📦 en recette', STATUT_EN_PRODUCTION].freeze
  TYPE_DE_LISTE = { 'fournies' => 'expose', 'fournisseuses' => 'expose', 'integrees' => 'consomme', 'solutions' => 'consomme', 'integratrices' => 'consomme', 'sources' => 'redistribue', 'redistributrices' => 'redistribue' }.freeze

  belongs_to :integratrice, class_name: 'Solution'
  belongs_to :integree, class_name: 'Solution'
  has_and_belongs_to_many :demarches, before_add: :ecarte_si_hors_regle

  enum :type_integration, %w[expose consomme redistribue].index_with(&:itself)
  normalizes :grist_id, with: ->(valeur) { valeur.presence }
  validates :grist_id, uniqueness: true, allow_nil: true
  validates :type_integration, presence: true
  validate :une_seule_fois_sur_la_fiche, if: -> { integratrice_id && integree_id && paire_modifiee? }
  validates :statut, inclusion: { in: STATUTS }, allow_blank: true
  before_save { self.statut = nil if expose? }
  validate { errors.add(:base, :redistribution_sans_statut) if redistribue? && statut.present? }
  validate { errors.add(:base, :solution_integree_elle_meme) if integratrice_id && integratrice_id == integree_id }
  validate { demarches_hors_regle.each { errors.add(:base, :demarche_hors_regle, nom: it.nom) } }
  validate { errors.add(:base, redistribue? ? :redistributrice_hors_categorie : :integratrice_hors_fiche) if integratrice && !integratrice.peut_relier_en?(type_integration) }
  validate { errors.add(:base, redistribue? ? :source_hors_categorie : :fournie_hors_donnees) if integree && !integree.peut_etre_reliee_en?(type_integration) }
  validate :redistribution_sans_boucle
  attr_accessor :utiles_retirees

  scope :ajoutees, -> { where("integrations.brouillon->>'ajoutee' = '1'") }
  scope :parues, -> { where.not(id: Integration.unscoped.ajoutees) }
  scope :en_production, -> { parues.where(statut: STATUT_EN_PRODUCTION) }
  scope :portees_par, ->(solution) { where("integrations.brouillon->>'porteuse_id' = ?", solution.id.to_s) }
  scope :dont_le_brouillon_touche, lambda { |solution|
    where(":id IN (integrations.brouillon->>'porteuse_id', integrations.brouillon->>'integratrice_id', integrations.brouillon->>'integree_id')", id: solution.id.to_s)
  }
  scope :fournisseuses_des_api_integrees_par, lambda { |solution|
    expose.parues.where(integree_id: solution.integrations_comme_integratrice.consomme.parues.select(:integree_id))
  }
  scope :sur_la_fiche_de, ->(solution) { parues.or(portees_par(solution)) }
  def self.sources_redistribuees_par(solution_ids, sauf: nil)
    vues = Set.new
    a_suivre = Array(solution_ids)
    while a_suivre.any?
      a_suivre = redistribue.where(integratrice_id: a_suivre).where.not(id: sauf).pluck(:integree_id).uniq - vues.to_a
      vues.merge(a_suivre)
    end
    vues
  end

  def self.redistributions = redistribue.parues.pluck(:integratrice_id, :integree_id)

  def self.feuilles(solution_id, redistributions, vues = Set.new)
    sources = redistributions.filter_map { |api, source| source if api == solution_id }
    return Set[solution_id] if sources.empty? || !vues.add?(solution_id)

    sources.map { feuilles(it, redistributions, vues) }.reduce(:|)
  end

  def self.meme_donnee(solution_ids, redistributions = self.redistributions)
    cherchees = solution_ids.map { feuilles(it, redistributions) }.reduce(Set.new, :|)
    (solution_ids | redistributions.flatten).select { feuilles(it, redistributions).intersect?(cherchees) }
  end

  def self.ids_des_porteuses = where.not(brouillon: nil).select(Arel.sql("(brouillon->>'porteuse_id')::bigint"))

  attribute :retiree, :boolean, default: false

  PAIRE = %w[integratrice_id integree_id type_integration].freeze
  def valeurs_sur_la_fiche = PAIRE.map { brouillon.to_h.fetch(it, public_send(it)).to_s }
  def paire_en_base = PAIRE.map { attribute_in_database(it).to_s }
  def paire_en_attente? = valeurs_sur_la_fiche != paire_en_base
  def paire_modifiee? = will_save_change_to_integratrice_id? || will_save_change_to_integree_id? || will_save_change_to_type_integration?
  def libelle = "#{integratrice&.libelle_admin} → #{integree&.libelle_admin} (#{type_libelle.downcase})"
  def noms_des_editeurs = integratrice.organisations.flat_map { [it.nom, it.nom_long] }.compact_blank
  def type_libelle = self.class.human_attribute_name("type_integration.#{type_integration}")

  def self.ransackable_associations(_auth_object = nil) = %w[integratrice integree]
  scope :par_libelle_admin_de, ->(cote) { joins(cote).merge(Solution.par_libelle_admin).order(:id) }

  def self.ordre_public = [arel_table[:ordre].asc.nulls_last, Arel.sql("COALESCE(NULLIF(BTRIM(solutions.datagouv_titre), ''), solutions.nom)")]
  scope :dans_l_ordre_public, -> { joins(:integree).order(ordre_public) }

  def deplacer_a(position) = rangees.include?(self) ? super : refuser_le_rangement
  def rangees = Integration.where(id: Integration.de_la_fiche(integratrice, :fournies).map(&:id), integratrice:).expose.dans_l_ordre_public
  def rangee_dans?(liste) = liste.to_s == 'fournies' && persisted? && attribute_in_database(:type_integration) == 'expose' && !amenee_par_le_brouillon?(liste)

  def passe_par_un_brouillon? = [integratrice, integree].compact.any?(&:visible?)
  def existante? = persisted? && !ajoutee_au_brouillon?
  def en_ligne? = existante? && passe_par_un_brouillon?
  def portee_par?(solution) = solution.present? && brouillon.to_h['porteuse_id'] == solution.id
  def telle_que_sur_la_fiche_de(solution) = portee_par?(solution) ? appliquer_brouillon : self
  def ajoutee_au_brouillon? = brouillon.to_h['ajoutee'] == '1'
  def porteuse = Solution.find_by(id: brouillon.to_h['porteuse_id'])
  def id_de_la_fiche(liste) = attribute_in_database(:"#{self.class.colonne_fixe(liste)}_id")
  def id_de_la_fiche_demandee(liste) = public_send(:"#{self.class.colonne_fixe(liste)}_id")
  def amenee_par_le_brouillon?(liste) = id_de_la_fiche_demandee(liste) != id_de_la_fiche(liste) && portee_par?(solution_fixe(liste))
  def ajoutee_a_la_fiche?(liste) = ajoutee_au_brouillon? || amenee_par_le_brouillon?(liste)
  def en_attente_hors_de_la_fiche?(liste) = en_attente_ailleurs?(id_de_la_fiche(liste), id_de_la_fiche_demandee(liste))

  def fiche_de(liste, fiche_id = nil)
    return solution_fixe(liste) unless persisted?

    fiche_id.present? && fiche_id.to_s == brouillon.to_h['porteuse_id'].to_s ? porteuse : Solution.find(id_de_la_fiche(liste))
  end

  def en_attente_ailleurs?(*fiche_ids) = fiche_ids.compact.any? ? brouillon? && fiche_ids.exclude?(brouillon['porteuse_id']) : en_attente_hors_de_sa_page?
  def en_attente_hors_de_sa_page? = existante? && brouillon? && porteuse&.visible?
  def retrait_en_attente? = brouillon.to_h['retiree'] == '1'

  def retirer(fiche:)
    return refuser_hors_de_la_porteuse if en_attente_ailleurs?(fiche&.id)

    existante? && porteuse_du_changement(fiche, copie_avec_le_brouillon({})) ? enregistrer({ 'retiree' => '1' }, fiche:) : Recommandation.en_retirant_les_utiles_de(self) { destroy! }
  end

  def self.colonne_fixe(liste) = liste.to_s.in?(%w[integratrices fournisseuses redistributrices]) ? :integree : :integratrice
  def self.colonne_mobile(liste) = colonne_fixe(liste) == :integree ? :integratrice : :integree
  def solution_fixe(liste) = public_send(self.class.colonne_fixe(liste))

  def de_la_liste?(liste) = TYPE_DE_LISTE[liste.to_s] == type_integration && cible_de_la_liste?(liste)
  def cible_de_la_liste?(liste) = liste.to_s.in?(%w[integrees solutions]) ? entre_deux_fiches? == (liste.to_s == 'solutions') : true
  def entre_deux_fiches? = integree.present? && integratrice.present? && integree.fiche? && integratrice.fiche?

  scope :dans_l_ordre_de, ->(liste) { liste.to_s == 'fournies' ? dans_l_ordre_public : par_libelle_admin_de(colonne_mobile(liste)) }

  def self.de_la_fiche(solution, liste)
    lignes = where(colonne_fixe(liste) => solution).or(portees_par(solution)).sur_la_fiche_de(solution)
    lignes.dans_l_ordre_de(liste).preload(colonne_mobile(liste)).map { it.telle_que_sur_la_fiche_de(solution) }.select { it.sur_la_fiche?(solution, liste) }
  end

  def sur_la_fiche?(solution, liste) = solution.id.in?([id_de_la_fiche(liste), id_de_la_fiche_demandee(liste)]) && de_la_liste?(liste)

  def ajouter(fiche:)
    self.brouillon = ajout_dans(porteuse_du_changement(fiche))
    save
  rescue ActiveRecord::RecordNotUnique
    errors.add(:integree_id, :taken)
    false
  end

  def enregistrer(attributs, fiche:)
    return refuser_hors_de_la_porteuse if en_attente_ailleurs?(fiche&.id)

    attributs = attributs.to_h.stringify_keys
    porteuse = porteuse_du_changement(fiche, copie_avec_le_brouillon(attributs))
    return Recommandation.en_retirant_les_utiles_de(self) { ecrire_puis_ajouter(attributs, porteuse) } unless existante? && porteuse

    transaction { enregistrer_dans_le_brouillon(attributs, porteuse) || raise(ActiveRecord::Rollback) } || false
  end

  def self.publier_ou_confier_celles_de(solution)
    refusee = portees_par(solution).find { |ligne| !Recommandation.en_retirant_les_utiles_de(ligne, annoncer_a: solution) { ligne.publier_ou_confier(solution) } }
    return true unless refusee

    solution.errors.add(:base, :integration_refusee, libelle: refusee.libelle, erreurs: refusee.errors.full_messages.to_sentence)
    false
  end

  def publier_ou_confier(solution)
    return publier_avec_la_porteuse if solution.visible?

    porteuse = porteuse_du_changement(nil, copie_avec_le_brouillon({}))
    existante? && porteuse ? update(brouillon: brouillon.merge('porteuse_id' => porteuse.id)) : publier_avec_la_porteuse(ajout_dans(porteuse))
  end

  def abandonner_avec_la_porteuse! = ajoutee_au_brouillon? ? destroy! : abandonner_brouillon!

  def demarches_autorisees
    return Demarche.none unless consomme?

    par_la_donnee = Demarche.where(id: Recommandation.where(solution_id: Integration.meme_donnee([integree_id])).select(:demarche_id))
    return par_la_donnee unless integree&.categorie_brique_logicielle?

    par_la_donnee.or(Demarche.where(id: Integration.where(integratrice: integree).joins(:demarches).select('demarches.id')))
  end

  def autorisee_pour?(demarche) = consomme? && (Integration.meme_donnee(Recommandation.where(demarche:).pluck(:solution_id)).include?(integree_id) || brique_de?(demarche))
  def brique_de?(demarche) = integree&.categorie_brique_logicielle? && demarche.integrations.exists?(integratrice_id: integree_id)
  def demarches_proposees = demarches_autorisees.or(Demarche.where(id: demarche_ids))

  def demarches_a_proposer = expose? ? Recommandation.demarches_de_la_carte(integratrice_id, integree_id) : demarches_proposees
  def demarches_cochees_ids = expose? ? Recommandation.demarches_ou_utile(integree_id, demarches_a_proposer) : demarche_ids

  protected

  def ranger_a(rang) = (update!(ordre: rang) unless ordre == rang)

  private

  def une_seule_fois_sur_la_fiche
    deja = type_deja_sur_la_fiche
    errors.add(:integree_id, deja == type_integration ? :taken : :"taken_#{deja}") if deja
  end

  def type_deja_sur_la_fiche = Integration.where.not(id:).where("integrations.integratrice_id = :id OR integrations.brouillon->>'integratrice_id' = :id", id: integratrice_id.to_s).flat_map { [it.valeurs_sur_la_fiche, it.paire_en_base] }.find { it.first(2) == [integratrice_id.to_s, integree_id.to_s] }&.last

  def publier_avec_la_porteuse(suite = nil)
    appliquer_brouillon
    return destroy! if retiree?

    evenement = suite ? 'brouillon' : 'publication'
    changed? ? avec_evenement(evenement) { update(brouillon: suite) } : ecrire_le_brouillon(suite, evenement)
  end

  def porteuse_du_changement(fiche, demandee = self)
    demandes = [demandee.integratrice, demandee.integree]
    cotes = en_ligne? ? [integratrice, integree] : demandes
    [porteuse, fiche, *cotes].compact.find { it.in?(cotes | demandes) && it.visible? }
  end

  def ajout_dans(porteuse) = ({ 'ajoutee' => '1', 'porteuse_id' => porteuse.id, 'modifie_le' => Time.current } if porteuse)

  def enregistrer_dans_le_brouillon(attributs, porteuse)
    demarches = attributs.extract!('demarche_ids')
    (demarches.empty? || update(demarches)) &&
      enregistrer_brouillon(attributs.merge('porteuse_id' => porteuse.id, 'modifie_le' => Time.current))
  end

  def sans_les_reperes(attributs) = super.except('porteuse_id', 'modifie_le', 'ajoutee')

  def ecrire_puis_ajouter(attributs, porteuse)
    ecrite = with_transaction_returning_status do
      assign_attributes(sans_les_reperes(brouillon).merge(attributs, 'brouillon' => ajout_dans(porteuse)))
      save
    end
    restore_attributes(%w[brouillon]) unless ecrite
    ecrite
  end

  def erreurs_bloquantes(attributs, _contexte) = copie_avec_le_brouillon(attributs).tap(&:validate).errors.objects

  def refuser_hors_de_la_porteuse
    errors.add(:base, :en_attente_ailleurs, nom: porteuse.libelle_admin)
    false
  end

  def refuser_le_rangement
    errors.add(:base, :pas_fournie)
    false
  end

  def demarches_ecartees = @demarches_ecartees ||= []

  def redistribution_sans_boucle
    return unless redistribue? && integratrice && integree && Integration.sources_redistribuees_par(integree.id, sauf: id).include?(integratrice.id)

    errors.add(:base, :boucle_de_redistribution, source: integree.nom, api: integratrice.nom)
  end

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
