import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["champ"]

  choisir({ target }) {
    if (target.dataset.onglet) this.champTarget.value = target.dataset.onglet
  }

  suivre({ target }) {
    const lien = target.closest('a[href^="#"]')
    const panneau = lien && document.getElementById(lien.hash.slice(1))?.closest("[role=tabpanel]")
    if (panneau && this.element.contains(panneau)) window.dsfr(panneau).tabPanel.disclose()
  }
}
