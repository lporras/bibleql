import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["picker", "books", "editor", "citation", "preview", "suggestion"]
  static values = { preview: String, suggestions: String, discard: String }

  connect() {
    this.names = Array.from(this.booksTarget.options, option => option.value)
    this.indexes = new Map()
    this.guard = event => {
      if (this.changed && !this.editorTarget.contains(event.target) &&
          (event.type === "submit" || event.target.closest("a")) &&
          !window.confirm(this.discardValue)) event.preventDefault()
    }
    this.element.addEventListener("click", this.guard, true)
    this.element.addEventListener("submit", this.guard, true)
    if (this.hasCitationTarget && this.citationTarget.value) this.preview()
  }

  disconnect() {
    this.suggestion?.abort()
    clearTimeout(this.timer)
    this.request?.abort()
    this.element.removeEventListener("click", this.guard, true)
    this.element.removeEventListener("submit", this.guard, true)
  }

  dirty() {
    this.changed = true
    if (this.hasSuggestionTarget) {
      const fields = this.editorTarget.elements
      this.suggestionTarget.disabled = Boolean(fields.es.value.trim()) || fields.target.value !== fields.target.defaultValue
    }
  }
  cancel() { this.changed = false }

  useSuggestion({ params: { text } }) {
    const form = this.editorTarget
    const description = form.elements.es
    if (description.value.trim() || form.elements.target.value !== form.elements.target.defaultValue) return

    description.value = text
    form.elements.approve_es.checked = false
    form.querySelector("#ntbt_only").checked = true
    description.focus()
    this.dirty()
  }

  async suggest({ target }) {
    this.suggestion?.abort()
    const fold = value => value.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()
    const prefix = fold(target.value.trim())
    const parts = target.value.match(/^(.+?)\s+(\d*)(?::(\d*))?$/)
    if (!parts) {
      const names = this.names.filter(name => fold(name).startsWith(prefix))
      this.booksTarget.replaceChildren(...names.map(name => new Option(name, name + " ")))
      return
    }
    const [, book, chapter, verse] = parts
    const edition = this.pickerTarget.elements.edition.value
    const params = new URLSearchParams({ book, edition }).toString()
    const request = this.suggestion = new AbortController()
    if (!this.indexes.has(params)) {
      try {
        const response = await fetch(this.suggestionsValue + "?" + params, { signal: request.signal })
        if (!response.ok) return
        this.indexes.set(params, await response.json())
      } catch {
        return // Free text remains available without a suggestion list.
      }
    }
    if (request.signal.aborted) return
    const index = this.indexes.get(params)
    const options = verse === undefined
      ? Object.keys(index).map(n => book + " " + n + ":")
      : (index[chapter] || []).map(n => book + " " + chapter + ":" + n)
    this.booksTarget.replaceChildren(...options.map(label => new Option(label, label)))
  }

  preview() {
    clearTimeout(this.timer)
    this.request?.abort()
    this.previewTarget.textContent = ""
    const target = this.citationTarget.value.trim()
    if (!target.includes(":")) return

    const request = this.request = new AbortController()
    this.timer = setTimeout(async () => {
      const params = new URLSearchParams(new FormData(this.pickerTarget))
      params.set("target", target)
      try {
        const response = await fetch(this.previewValue + "?" + params, { signal: request.signal })
        const data = await response.json()
        if (!request.signal.aborted) this.previewTarget.textContent = data.error || data.reference + " · " + data.text
      } catch (error) {
        if (!request.signal.aborted) this.previewTarget.textContent = "⚠ " + error.message
      }
    }, 300)
  }
}
