# frozen_string_literal: true

RSpec.describe WiblioReviews::Store do
  describe ".path_for" do
    it "keeps Dev reports at their existing location" do
      expect(described_class.path_for("dev.enstef.de")).to eq(
        File.join(Dir.home, "code/wiblio-dev-runtime/reviews/dev.sqlite3"),
      )
    end

    it "never falls back to Dev for unknown or unconfigured sites" do
      expect(described_class.path_for("other.invalid")).to be_nil
      expect(described_class.path_for("team.enstef.de", team_enabled: false)).to be_nil
    end

    it "uses a separate database on an explicitly enabled Team host" do
      expect(described_class.path_for("team.enstef.de", team_enabled: true)).to eq(
        "/srv/wiblio/reviews/team.sqlite3",
      )
    end
  end
end
