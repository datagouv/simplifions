module CocheAvantLaRegle
  def cocher_avant_la_regle(demarche, integration)
    Integration.connection.execute("INSERT INTO demarches_integrations (demarche_id, integration_id) VALUES (#{Integer(demarche.id)}, #{Integer(integration.id)})")
  end
end

RSpec.configure { it.include CocheAvantLaRegle }
