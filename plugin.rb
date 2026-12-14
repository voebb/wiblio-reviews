# frozen_string_literal: true

# name: wiblio-reviews
# about: Private screenshot reports for invited Wiblio Dev testers.
# version: 1.0.0
# authors: enstef

register_asset "stylesheets/wiblio-reviews.scss"
register_svg_icon "bug"

module ::WiblioReviews
  class Engine < ::Rails::Engine
    engine_name "wiblio_reviews"
    isolate_namespace WiblioReviews
    config.autoload_paths << File.join(config.root, "lib")
  end
end
