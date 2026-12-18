import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["titre", "bouton", "editeur"]

  modifier() {
    this.basculer(true)
    this.editeurTarget.querySelector("input[type=text]").focus()
  }

  annuler() {
    this.editeurTarget.querySelectorAll("input[type=radio]").forEach((choix) => (choix.checked = choix.defaultChecked))
    this.basculer(false)
    this.boutonTarget.focus()
  }

  basculer(enCours) {
    if (this.hasTitreTarget) this.titreTarget.classList.toggle("fr-hidden", enCours)
    this.boutonTarget.classList.toggle("fr-hidden", enCours)
    this.editeurTarget.classList.toggle("fr-hidden", !enCours)
  }
}
