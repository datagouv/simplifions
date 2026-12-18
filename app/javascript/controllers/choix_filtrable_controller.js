import { Controller } from "@hotwired/stimulus"

const sansAccent = (texte) => texte.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase()

export default class extends Controller {
  static targets = ["filtre", "element", "resultats"]
  static values = { modele: String, espace: String, formulaire: String }

  connect() {
    this.recocherLeChoixDuServeur()
    this.remettreLeChoix()
  }

  recocherLeChoixDuServeur() {
    const duServeur = this.element.querySelector("input[type=radio][checked]")
    if (duServeur && !this.element.querySelector("input[type=radio]:checked")) duServeur.checked = true
  }

  ouvrir() {
    this.charger()
    this.ouvert = true
    this.filtrer()
  }

  saisir() {
    this.recherche = true
    this.filtrer()
  }

  effacer() {
    this.filtreTarget.value = ""
    this.recherche = false
    this.ouvrir()
    this.filtreTarget.focus()
  }

  quitter({ relatedTarget }) {
    if (!relatedTarget || !this.element.contains(relatedTarget)) this.remettreLeChoix()
  }

  remettreLeChoix() {
    this.filtreTarget.value = this.nomChoisi()
    this.recherche = false
    this.fermer()
  }

  choisir() {
    if (this.auClavier) {
      this.filtreTarget.value = this.nomChoisi()
      this.recherche = false
      return
    }
    this.remettreLeChoix()
    this.filtreTarget.focus()
  }

  noterLeClavier() {
    this.auClavier = true
  }

  noterLaSouris() {
    this.auClavier = false
  }

  echapper() {
    this.remettreLeChoix()
    this.filtreTarget.focus()
  }

  nomChoisi() {
    const choisi = this.element.querySelector("input[type=radio]:checked")
    return choisi ? choisi.closest("[data-choix-filtrable-nom]").dataset.choixFiltrableNom : ""
  }

  fermer() {
    this.ouvert = false
    this.filtrer()
  }

  filtrer() {
    const mots = sansAccent(this.recherche ? this.filtreTarget.value : "").split(/\s+/).filter(Boolean)
    if (mots.length) this.charger()
    this.elementTargets.forEach((element) => {
      const texte = sansAccent(`${element.dataset.choixFiltrableNom} ${element.dataset.choixFiltrableMotsCles}`)
      const visible = mots.length ? mots.every((mot) => texte.includes(mot)) : this.ouvert
      element.classList.toggle("fr-hidden", !visible)
    })
    this.resultatsTarget.classList.toggle("fr-background-alt--grey", this.ouvert || mots.length > 0)
    this.resultatsTarget.classList.toggle("fr-hidden", !this.ouvert && !mots.length)
  }

  charger() {
    if (this.elementTargets.length > 1) return

    const duServeur = this.element.querySelector("input[type=radio][checked]")
    const actuel = duServeur?.value
    const prefixe = this.modeleValue
    const copie = document.getElementById(prefixe).content.cloneNode(true)
    const horsModele = duServeur && !copie.querySelector(`input[value="${actuel}"]`) ? [duServeur.closest("[data-choix-filtrable-nom]")] : []
    copie.querySelectorAll("input").forEach((choix) => {
      choix.id = choix.id.replace(prefixe, this.espaceValue)
      choix.setAttribute("form", this.formulaireValue)
      choix.defaultChecked = choix.checked = choix.value === actuel
    })
    copie.querySelectorAll("label").forEach((libelle) => libelle.setAttribute("for", libelle.getAttribute("for").replace(prefixe, this.espaceValue)))
    this.resultatsTarget.querySelector(".fr-grid-row").replaceChildren(...horsModele, copie)
  }
}
