# frozen_string_literal: true

require "vips"

RSpec.describe WiblioReviews::ReportsController, type: :request do
  fab!(:reporter, :user)
  fab!(:other, :user)
  fab!(:admin)

  let(:path) { "/wiblio-reviews/reports" }
  let(:image) { Base64.strict_encode64(Vips::Image.black(10, 10).pngsave_buffer) }
  let(:data) do
    {
      request_id: SecureRandom.uuid,
      png: image,
      comment: "Test",
      page: "discovery.latest",
      width: 900,
      height: 600,
      screen_width: 1000,
      screen_height: 800,
      theme: 2,
      url: "not-stored",
      admin: true,
      reporter_id: admin.id,
    }
  end

  before do
    @dir = Dir.mktmpdir
    WiblioReviews::Store.stubs(:database).returns(File.join(@dir, "test.sqlite3"))
  end

  after { FileUtils.remove_entry_secure(@dir) }

  def submit
    post "#{path}.json", params: { review_secret: data }, as: :json
    expect(response.status).to eq(200)
    response.parsed_body.fetch("id")
  end

  it "requires a login" do
    get "#{path}.json"
    expect(response.status).to eq(403)
  end

  it "returns one private report for a retried submission" do
    sign_in(reporter)
    id = submit
    expect(submit).to eq(id)
    get "#{path}/#{id}.json"
    expect(response.headers["Cache-Control"]).to include("no-store")
    expect(response.parsed_body).to include(
      "reporter" => reporter.username,
      "actions" => [],
      "status" => "open",
    )
    expect(response.parsed_body["context"]).not_to have_key("url")
    expect(Base64.strict_decode64(response.parsed_body["png"])).to start_with("\x89PNG".b)
  end

  it "hides other users' reports and images and refuses changes by non-admins" do
    sign_in(reporter)
    id = submit
    sign_in(other)
    get "#{path}.json"
    expect(response.parsed_body["reviews"]).to eq([])
    get "#{path}/#{id}.json"
    expect(response.status).to eq(404)
    patch "#{path}/#{id}.json",
          params: {
            review_secret: {
              revision: 0,
              status: "in_progress",
            },
          },
          as: :json
    expect(response.status).to eq(403)
  end

  it "allows admins to take a report and detects a stale change" do
    sign_in(reporter)
    id = submit
    sign_in(admin)
    patch "#{path}/#{id}.json",
          params: {
            review_secret: {
              revision: 0,
              status: "in_progress",
            },
          },
          as: :json
    expect(response.parsed_body["status"]).to eq("in_progress")
    patch "#{path}/#{id}.json",
          params: {
            review_secret: {
              revision: 0,
              status: "ready",
              reason: "Test",
            },
          },
          as: :json
    expect(response.status).to eq(409)
  end

  it "rejects a malformed image" do
    sign_in(reporter)
    post "#{path}.json",
         params: {
           review_secret: data.merge(png: Base64.strict_encode64("not PNG")),
         },
         as: :json
    expect(response.status).to eq(422)
  end
end
