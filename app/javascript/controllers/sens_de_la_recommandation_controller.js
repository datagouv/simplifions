import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.afficher()
  }

  afficher() {
    const parametres = this.element.form.elements["recommandation[parametres_a_saisir]"]
    const inutile = this.element.value === "transmettre" && !parametres.value.trim()
    parametres.closest(".fr-input-group").classList.toggle("fr-hidden", inutile)
  }
}
