import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { cible: String, bloc: String }

  aller() {
    if (this.hasBlocValue) document.getElementById(this.blocValue)?.classList.remove("fr-hidden")
    const champ = document.getElementById(this.cibleValue)
    champ?.scrollIntoView({ block: "center" })
    champ?.focus({ preventScroll: true })
  }
}
