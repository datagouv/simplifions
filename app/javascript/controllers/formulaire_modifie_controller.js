import { Controller } from "@hotwired/stimulus"

const QUESTION = "Quitter sans enregistrer les modifications ?"
const enregistreSurPlace = (formulaire) => "enregistreSurPlace" in formulaire.dataset
const coche = (champ) => champ.type === "checkbox" || champ.type === "radio"
const options = (champ) => (champ.tagName === "SELECT" ? [...champ.options] : [])
const differe = (champ) =>
  coche(champ) ? champ.checked !== champ.defaultChecked
    : options(champ).some((option) => option.selected !== option.defaultSelected) || ("defaultValue" in champ && champ.value !== champ.defaultValue)
const remettre = (champ) => {
  if (coche(champ)) champ.checked = champ.defaultChecked
  else if (champ.tagName === "SELECT") options(champ).forEach((option) => (option.selected = option.defaultSelected))
  else champ.value = champ.defaultValue
}
const saisieModifiee = (bouton) => [...(bouton.form?.elements || [])].some((champ) => champ.matches("[data-saisie-sur-place]") && differe(champ))
const saisieSurPlaceEnCours = () => [...document.querySelectorAll("[data-enregistrer-sur-place]")].some((bouton) => bouton.hasAttribute("data-refusee") || saisieModifiee(bouton))
const activerLesEnregistrementsSurPlace = () => {
  const actif = document.activeElement
  document.querySelectorAll("[data-enregistrer-sur-place]").forEach((bouton) => {
    bouton.disabled = !bouton.hasAttribute("data-refusee") && !saisieModifiee(bouton)
  })
  if (actif?.disabled) actif.closest("dialog, li")?.querySelector("[role=status] [autofocus]")?.focus()
}

export default class extends Controller {
  static values = { modifie: Boolean, fiche: String }

  connect() {
    document.addEventListener("submit", this.soumettre, true)
    document.addEventListener("input", this.suivreLaSaisieSurPlace)
    document.addEventListener("turbo:submit-start", this.partir)
    document.addEventListener("turbo:submit-end", this.terminer)
    document.addEventListener("turbo:before-visit", this.visiter)
    document.addEventListener("turbo:before-stream-render", this.rendreLeFlux)
    document.addEventListener("turbo:before-morph-element", this.garderLaSaisie)
    window.navigation?.addEventListener("navigate", this.revenir)
    window.addEventListener("beforeunload", this.decharger)
  }

  disconnect() {
    document.removeEventListener("submit", this.soumettre, true)
    document.removeEventListener("input", this.suivreLaSaisieSurPlace)
    document.removeEventListener("turbo:submit-start", this.partir)
    document.removeEventListener("turbo:submit-end", this.terminer)
    document.removeEventListener("turbo:before-visit", this.visiter)
    document.removeEventListener("turbo:before-stream-render", this.rendreLeFlux)
    document.removeEventListener("turbo:before-morph-element", this.garderLaSaisie)
    window.navigation?.removeEventListener("navigate", this.revenir)
    window.removeEventListener("beforeunload", this.decharger)
    document.documentElement.removeAttribute("data-fiche-modifiee")
  }

  modifieValueChanged() {
    const enregistrer = [...this.element.elements].filter((champ) => champ.hasAttribute("data-enregistrer"))
    enregistrer.forEach((bouton) => (bouton.disabled = !this.modifieValue))
    document.documentElement.toggleAttribute("data-fiche-modifiee", this.modifieValue)
  }

  marquer(event) {
    if (event.target.matches("[data-saisie-sur-place]")) return activerLesEnregistrementsSurPlace()
    if (event.target.name && event.target.form === this.element) this.modifieValue = true
  }

  quitter() {
    if (!this.modifieValue && !saisieSurPlaceEnCours()) return true
    if (!confirm(QUESTION)) return false
    this.element.reset()
    this.modifieValue = false
    return true
  }

  annuler({ currentTarget }) {
    if (this.ficheValue) {
      this.modifieValue = false
      return window.Turbo.visit(this.ficheValue, { action: "replace" })
    }
    currentTarget.querySelectorAll("input, textarea, select").forEach(remettre)
    this.modifieValue = [...this.element.elements].some((champ) => champ.name && differe(champ))
  }

  suivreLaSaisieSurPlace = ({ target }) => {
    if (target.matches?.("[data-saisie-sur-place]") && !this.element.contains(target)) activerLesEnregistrementsSurPlace()
  }

  soumettre = (event) => {
    if (event.target === this.element || enregistreSurPlace(event.target)) return
    if (this.modifieValue && !confirm(QUESTION)) event.preventDefault()
  }

  partir = (event) => {
    if (enregistreSurPlace(event.target)) return
    this.modifieAvantEnvoi = this.modifieValue
    this.modifieValue = false
  }

  terminer = (event) => {
    if (enregistreSurPlace(event.target)) return
    if (!event.detail.success) this.modifieValue = this.modifieAvantEnvoi
  }

  rendreLeFlux = (event) => {
    const rendre = event.detail.render
    event.detail.render = async (flux) => {
      const cochees = [...document.querySelectorAll("[type=radio]:checked")]
      await rendre(flux)
      cochees.filter((choix) => choix.isConnected).forEach((choix) => (choix.checked = true))
      this.modifieValueChanged()
      activerLesEnregistrementsSurPlace()
    }
  }

  garderLaSaisie = (event) => {
    const { currentElement: champ, newElement: nouveau } = event.detail
    if (champ.matches?.("[data-saisie-sur-place]") && differe(champ) && champ.value !== nouveau.value) event.preventDefault()
  }

  visiter = (event) => {
    if (!this.quitter()) event.preventDefault()
  }

  revenir = (event) => {
    if (event.navigationType === "traverse" && event.cancelable && !this.quitter()) event.preventDefault()
  }

  decharger = (event) => {
    if (this.modifieValue || saisieSurPlaceEnCours()) event.preventDefault()
  }
}
