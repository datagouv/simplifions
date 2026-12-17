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

    const formulaire = document.getElementById(target.closest("[data-deplacement]").dataset.deplacement)
    const bouton = formulaire.querySelector("[name=position]")
    bouton.value = target.value
    target.defaultValue = target.value
    formulaire.requestSubmit(bouton)
  }

  deplacer(poignee, sens) {
    const formulaire = document.getElementById(poignee.closest("[data-deplacement]").dataset.deplacement)
    formulaire.requestSubmit(formulaire.querySelector(`[name=sens][value=${sens}]`))
  }

  ranger = ({ item, oldDraggableIndex, newDraggableIndex }) => {
    if (oldDraggableIndex === newDraggableIndex) return

    const formulaire = document.getElementById(item.dataset.deplacement)
    const bouton = formulaire.querySelector("[name=position]")
    bouton.value = newDraggableIndex + 1
    if (formulaire.elements.fenetre) formulaire.elements.fenetre.value = item.dataset.fenetre
    formulaire.requestSubmit(bouton)
  }
}
