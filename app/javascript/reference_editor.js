import { Turbo } from "@hotwired/turbo-rails"
import { Application } from "@hotwired/stimulus"
import ReferencesController from "controllers/references_controller"

// Leave navigation outside the editor to ActiveAdmin.
Turbo.session.drive = false
Application.start().register("references", ReferencesController)
