require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup -- rswag response groups each need their own setup

RSpec.describe "API v1 server" do
  path "/api/v1/server" do
    get "What this server accepts and can do" do
      operationId "getServer"
      tags "Server"
      description "Open to clients without a token, so that a sign-in screen can use it."
      produces "application/json"
      security []

      response "200", "the server" do
        schema "$ref" => "#/components/schemas/ServerInfo"
        before do
          allow(Snugread).to receive(:mail_configured?).and_return(false)
          allow(BookUpload).to receive(:max_size).and_return(1234)
        end

        run_test! do |response|
          expect(response.parsed_body).to eq("identifier" => Setting.first.server_identifier, "can_send_email" => false, "max_upload_size" => 1234,
                                             "upload_formats" => %w[ epub pdf cbz cbr mobi azw3 ], "finished_percentage" => 0.98,
                                             "features" => %w[ book_text_search book_changes api_token_creation duplicated_pages book_verification search_by_meaning_state ])
        end
      end
    end
  end

  it "keeps its identifier from one request and one address to the next" do
    identifiers = %w[ books.example.com 192.0.2.10 ].map do |host|
      get "/api/v1/server", headers: { "Host" => host }
      response.parsed_body["identifier"]
    end

    expect(identifiers).to eq([ Setting.instance.server_identifier ] * 2)
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup
