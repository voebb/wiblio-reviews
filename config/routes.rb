# frozen_string_literal: true

WiblioReviews::Engine.routes.draw do
  resources :reports,
            only: %i[index show create update],
            defaults: {
              format: :json,
            },
            constraints: {
              id: /\d+/,
            }
end

Discourse::Application.routes.draw { mount ::WiblioReviews::Engine, at: "wiblio-reviews" }
