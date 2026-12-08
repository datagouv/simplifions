import { Controller } from "@hotwired/stimulus"

const valeurDOrigine = (select) => ([...select.options].find((option) => option.defaultSelected) ?? select.options[0])?.value
const modifie = (select) => select.value !== valeurDOrigine(select)

export default class extends Controller {
  static targets = ["bouton"]

  connect() {
    this.verifier()
  }

  verifier() {
    if (!this.hasBoutonTarget) return

    const sansChangement = ![...this.element.querySelectorAll("select")].some(modifie)
    this.boutonTarget.setAttribute("aria-disabled", sansChangement)
  }

  bloquer(event) {
    if (this.boutonTarget.getAttribute("aria-disabled") === "true") event.preventDefault()
  }
}
