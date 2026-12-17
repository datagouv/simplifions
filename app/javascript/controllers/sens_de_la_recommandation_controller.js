import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["aide"]
  static values = { libelles: Object }

  connect() {
    this.element.querySelectorAll("[type=radio]").forEach((choix) => (choix.checked ||= choix.defaultChecked))
    this.afficher()
  }

  afficher() {
    const choix = this.element.querySelector(":checked")
    const parametres = choix.form.elements["recommandation[parametres_a_saisir]"]
    const partage = choix.value === "transmettre"
    const inutile = partage && !parametres.value.trim()
    parametres.closest(".fr-input-group").classList.toggle("fr-hidden", inutile)
    if (this.hasAideTarget) this.aideTarget.classList.toggle("fr-hidden", !partage)
    if (this.hasLibellesValue) this.renommerLesDonnees(choix.form, partage)
  }

  renommerLesDonnees(formulaire, partage) {
    const libelle = formulaire.elements["recommandation[donnees_utiles]"].labels[0]
    libelle.firstChild.textContent = partage ? this.libellesValue.partage : this.libellesValue.recuperation
  }
}
