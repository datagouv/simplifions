module IntegrationsHelper
  def couleur_integration(integrees, utiles)
    pourcentage = integrees * 100 / utiles
    if pourcentage >= 75 then 'green'
    elsif pourcentage >= 50 then 'yellow'
    elsif pourcentage >= 25 then 'orange'
    else 'red'
    end
  end

  def titre_groupe_donnees(bouquet) = bouquet || t('public.autres_donnees_utiles')

  ONGLETS_D_INTEGRATIONS = { fournies: 'api-fournies', integrees: 'api-integrees', solutions_integrees: 'solutions-integrees',
                             integratrices: 'integratrices', sources: 'sources', redistributrices: 'redistributrices' }.freeze

  def libelles_des_onglets_d_integrations(solution)
    solution.nombres_d_integrations.merge(nombres_de_redistributions(solution)).to_h do |liste, nombre|
      [ONGLETS_D_INTEGRATIONS.fetch(liste), "#{t("admin.integrations_de_la_solution.#{liste}")} (#{nombre})"]
    end
  end

  def nombres_de_redistributions(solution)
    { sources: (Integration.de_la_fiche(solution, :sources).size if solution.redistributrice_possible?),
      redistributrices: (Integration.de_la_fiche(solution, :redistributrices).size unless solution.fiche?) }.compact
  end

  def ligne_vide(liste, solution_id)
    Integration.new("#{Integration.colonne_fixe(liste)}_id": solution_id, type_integration: Integration::TYPE_DE_LISTE[liste.to_s])
  end

  def lignes_d_integrations(solution, liste) = [*Integration.de_la_fiche(solution, liste), ligne_vide(liste, solution.id)]

  def sens_du_focus(sens, rang, nombre)
    return 'descendre' if sens == 'monter' && rang == 1
    return 'monter' if sens == 'descendre' && rang == nombre

    sens
  end
end
