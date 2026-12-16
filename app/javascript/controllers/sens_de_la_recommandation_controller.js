import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { libelles: Object }

  connect() {
    this.afficher()
  }

  afficher() {
    const parametres = this.element.form.elements["recommandation[parametres_a_saisir]"]
    const partage = this.element.type === "checkbox" ? this.element.checked : this.element.value === "transmettre"
    const inutile = partage && !parametres.value.trim()
    parametres.closest(".fr-input-group").classList.toggle("fr-hidden", inutile)
    if (this.hasLibellesValue) this.renommerLesDonnees(partage)
  }

  renommerLesDonnees(partage) {
    const libelle = this.element.form.elements["recommandation[donnees_utiles]"].labels[0]
    libelle.firstChild.textContent = partage ? this.libellesValue.partage : this.libellesValue.recuperation
  }
}
