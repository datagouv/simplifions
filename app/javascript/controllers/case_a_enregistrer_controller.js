import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["case", "cochee", "decochee"]
  static values = { publiee: Boolean }

  connect() {
    this.cocheeAuDepart = this.caseTarget.checked
    this.descriptionAuDepart = this.caseTarget.getAttribute("aria-describedby")
  }

  signaler() {
    const changee = this.caseTarget.checked !== this.cocheeAuDepart
    const decochee = changee && !this.caseTarget.checked
    this.caseTarget.indeterminate = decochee && this.publieeValue
    this.cocheeTarget.classList.toggle("fr-hidden", !(changee && this.caseTarget.checked))
    this.decocheeTarget.classList.toggle("fr-hidden", !decochee)
    const description = [this.descriptionAuDepart, changee && this.cocheeTarget.parentElement.id].filter(Boolean).join(" ")
    if (description) this.caseTarget.setAttribute("aria-describedby", description)
    else this.caseTarget.removeAttribute("aria-describedby")
  }
}
