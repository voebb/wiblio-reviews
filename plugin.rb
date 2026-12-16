# frozen_string_literal: true

# name: wiblio-reviews
# about: Private screenshot reports for invited Wiblio testers.
# version: 1.1.0
# authors: Wiblio

# Developed by enstef.

register_asset "stylesheets/wiblio-reviews.scss"
register_svg_icon "bug"

module ::WiblioReviews
  class Engine < ::Rails::Engine
    engine_name "wiblio_reviews"
    isolate_namespace WiblioReviews
    config.autoload_paths << File.join(config.root, "lib")
  end
end
