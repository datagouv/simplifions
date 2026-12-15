import { Controller } from "@hotwired/stimulus"

const sansAccent = (texte) => texte.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase()
const pluriel = (nombre, mot) => `${nombre} ${mot}${nombre > 1 ? "s" : ""}`

export default class extends Controller {
  static targets = ["filtre", "element", "compte", "resultats", "production"]

  connect() {
    this.filtrer()
  }

  elementTargetConnected() {
    if (this.hasCompteTarget) this.compter()
  }

  ouvrir() {
    this.ouvert = true
    this.filtrer()
  }

  effacer() {
    this.filtreTarget.value = ""
    this.fermer()
    this.filtreTarget.focus()
  }

  quitter({ relatedTarget }) {
    if (relatedTarget && !this.element.contains(relatedTarget) && !this.filtreTarget.value.trim()) this.fermer()
  }

  fermer() {
    this.ouvert = false
    this.filtrer()
  }

  filtrer() {
    const mots = sansAccent(this.filtreTarget.value).split(/\s+/).filter(Boolean)
    const seulementEnProduction = this.hasProductionTarget && this.productionTarget.checked
    this.elementTargets.forEach((element) => {
      const texte = sansAccent(`${element.querySelector("label").textContent} ${element.dataset.listeFiltrableMotsCles ?? ""}`)
      const gardee = element.querySelector("input").checked || "listeFiltrableEnErreur" in element.dataset
      const ecartee = seulementEnProduction && element.dataset.listeFiltrableEnProduction === "false" && !gardee
      const visible = !ecartee && (mots.length ? mots.every((mot) => texte.includes(mot)) : this.ouvert || gardee)
      element.classList.toggle("fr-hidden", !visible)
    })
    this.resultatsTarget.classList.toggle("fr-background-alt--grey", this.ouvert || mots.length > 0)
    this.compter()
  }

  compter() {
    const coches = this.elementTargets.filter((element) => element.querySelector("input").checked).length
    const affiches = this.elementTargets.filter((element) => !element.classList.contains("fr-hidden")).length
    const total = this.elementTargets.length
    this.compteTarget.textContent = this.filtreTarget.value.trim()
      ? `${pluriel(affiches, "résultat")} sur ${total}, ${pluriel(coches, "coché")}`
      : `${pluriel(coches, "coché")} sur ${total}`
  }
}
