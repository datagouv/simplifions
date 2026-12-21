class InfolettresController < ApplicationController
  rate_limit to: 3, within: 1.minute, only: :create, with: -> { revenir_au_bloc('trop_de_demandes') }

  def create
    return revenir_au_bloc('demande_envoyee') if inscription[:reference].present?

    infolettre = Infolettre.new(email: inscription[:email], adresse_de_retour: infolettre_confirmee_url)
    return revenir_au_bloc('adresse_invalide') if infolettre.invalid?

    revenir_au_bloc(infolettre.inscrire ? 'demande_envoyee' : 'echec')
  end

  def confirmee = redirect_to(root_path, notice: t('infolettre.confirmee'))

  private

  def revenir_au_bloc(message)
    flash[:infolettre] = message
    redirect_to "#{url_from(request.referer) || root_path}#infolettre_email"
  end

  def inscription = params.expect(infolettre: %i[email reference])
end
