class InfolettresController < ApplicationController
  def confirmee = redirect_to(root_path, notice: t('infolettre.confirmee'))
end
