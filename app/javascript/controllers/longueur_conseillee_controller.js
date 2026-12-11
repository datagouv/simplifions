import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["champ", "message"]
  static values = { maximum: Number }

  mesurer() {
    const tropLong = this.champTarget.value.length > this.maximumValue
    this.messageTarget.classList.toggle("fr-hidden", !tropLong)
    if (tropLong) this.champTarget.setAttribute("aria-describedby", this.messageTarget.id)
    else this.champTarget.removeAttribute("aria-describedby")
  }
}
