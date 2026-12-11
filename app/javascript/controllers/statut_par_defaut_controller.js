import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["statut"]
  static values = { statut: String }

  preremplir({ target }) {
    if (target.type === "radio" && this.hasStatutTarget && !this.statutTarget.value) this.statutTarget.value = this.statutValue
  }
}
