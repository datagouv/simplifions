import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["aide"]
  static values = { libelles: Object }

  connect() {
    this.element.querySelectorAll("[type=radio]").forEach((choix) => (choix.checked ||= choix.defaultChecked))
    this.parametres = this.choix.form.elements["recommandation[parametres_a_saisir]"]
    this.parametres.addEventListener("input", this.avertir)
    this.afficher()
  }

  disconnect() {
    this.parametres.removeEventListener("input", this.avertir)
  }

  get choix() {
    return this.element.querySelector(":checked")
  }

  get partage() {
    return this.choix.value === "transmettre"
  }

  afficher() {
    const inutile = this.partage && !this.parametres.value.trim()
    this.parametres.closest(".fr-input-group").classList.toggle("fr-hidden", inutile)
    if (this.hasAideTarget) this.aideTarget.classList.toggle("fr-hidden", !this.partage)
    if (this.hasLibellesValue) this.renommerLesDonnees()
    this.avertir()
  }

  avertir = () => {
    const groupe = this.parametres.closest(".fr-input-group")
    const avertissement = groupe.querySelector("[data-avertissement-de-partage]")
    const refuse = groupe.classList.contains("fr-input-group--error")
    avertissement?.classList.toggle("fr-hidden", refuse || !(this.partage && this.parametres.value.trim()))
  }

  renommerLesDonnees() {
    const libelle = this.choix.form.elements["recommandation[donnees_utiles]"].labels[0]
    libelle.firstChild.textContent = this.partage ? this.libellesValue.partage : this.libellesValue.recuperation
  }
}
