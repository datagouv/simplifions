import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

export default class extends Controller {
  connect() {
    this.sortable = Sortable.create(this.element, {
      handle: "[data-poignee]",
      draggable: "[data-deplacement]",
      animation: 150,
      onEnd: this.ranger
    })
  }

  disconnect() {
    this.sortable.destroy()
  }

  monter({ target }) {
    this.deplacer(target, "monter")
  }

  descendre({ target }) {
    this.deplacer(target, "descendre")
  }

  placer({ target }) {
    if (target.value === "" || target.value === target.defaultValue) return

    target.defaultValue = target.value
    this.envoyer(target.closest("[data-deplacement]"), target.value)
  }

  deplacer(poignee, sens) {
    const formulaire = document.getElementById(poignee.closest("[data-deplacement]").dataset.deplacement)
    formulaire.requestSubmit(formulaire.querySelector(`[name=sens][value=${sens}]`))
  }

  ranger = ({ item, oldDraggableIndex, newDraggableIndex }) => {
    if (oldDraggableIndex === newDraggableIndex) return

    this.envoyer(item, newDraggableIndex + 1)
  }

  envoyer(element, position) {
    const formulaire = document.getElementById(element.dataset.deplacement)
    const bouton = formulaire.querySelector("[name=position]")
    bouton.value = position
    if (formulaire.elements.fenetre) formulaire.elements.fenetre.value = element.dataset.fenetre
    formulaire.requestSubmit(bouton)
  }
}
