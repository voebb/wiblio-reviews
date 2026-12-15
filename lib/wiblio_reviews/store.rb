# frozen_string_literal: true

require "open3"

module WiblioReviews
  class Store
    SCRIPT = File.expand_path("../../private/reviews.py", __dir__)

    def self.path_for(hostname, team_enabled: ENV["WIBLIO_TEAM_REVIEWS"] == "1")
      case hostname
      when "dev.enstef.de"
        File.join(Dir.home, "code/wiblio-dev-runtime/reviews/dev.sqlite3")
      when "team.enstef.de"
        "/srv/wiblio/reviews/team.sqlite3" if team_enabled
      end
    end

    def self.database
      raise "Use a temporary database for tests" if Rails.env.test?
      path_for(ENV["DISCOURSE_HOSTNAME"]) || raise(Discourse::NotFound)
    end

    def self.request(user, operation, data)
      actor = { id: user.id, username: user.username, admin: user.admin? }
      input = JSON.generate(user: actor, operation: operation, data: data)
      output, _, status =
        Open3.capture3(
          "/usr/bin/python3",
          "-I",
          "-B",
          SCRIPT,
          database,
          stdin_data: input,
          unsetenv_others: true,
        )
      raise "Review storage unavailable" unless status.success?
      JSON.parse(output)
    end
  end
end
