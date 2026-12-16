module DemarchesHelper
  def titre_demarche(demarche) = avec_icone(demarche.icone, demarche.nom)

  def mot_des_donnees(recommandation, cle) = t("public.donnees_utiles.#{nature_des_donnees(recommandation)}.#{cle}")

  def mot_du_sens(recommandation, cle) = t("public.sens.#{recommandation.sens}.#{cle}")

  def nature_des_donnees(recommandation)
    return :jeu if recommandation.solution.categorie_base_de_donnees?

    sources = recommandation.donnees_attendues.count(&:categorie_systeme_source?)
    return :api if sources.zero?

    sources == recommandation.donnees_attendues.size ? :sources : :mixte
  end

  def texte_de_la_demarche(demarche, cle)
    t("public.donnees_de_la_demarche.#{demarche.donnees_utiles.any?(&:categorie_systeme_source?) ? 'sources' : 'api'}.#{cle}")
  end

  def mention_de_l_utile(utile) = t("public.donnees_utiles.mention.#{utile.solution.categorie_systeme_source? ? 'source' : 'endpoint'}")

  def id_de_la_fenetre(recommandation_id, solution_id) = "#{recommandation_id ? "recommandation_#{recommandation_id}" : 'cas_usage'}_donnees_integrees_#{solution_id}"

  def avec_icone(icone, texte)
    return texte if icone.blank?

    safe_join([tag.span(icone, aria: { hidden: true }), ' ', texte])
  end
end
