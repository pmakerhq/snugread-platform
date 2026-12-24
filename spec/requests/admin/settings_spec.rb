require "rails_helper"

RSpec.describe "Admin settings" do
  let!(:admin) { create(:user, :admin) }

  it "is hidden from members" do
    sign_in_as(create(:user))
    get admin_settings_path
    expect(response).to have_http_status(:not_found)
  end

  context "when signed in as admin" do
    before { sign_in_as(admin) }

    it "explains how to enable AI identification when no backend is configured, and refuses to turn it on" do
      use_ai_backend(nil)
      get admin_settings_path
      expect(response.body).to include("No AI backend configured", "ANTHROPIC_API_KEY")

      patch admin_settings_path, params: { setting: { ai_identification: "1" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Setting.instance).not_to be_ai_identification
    end

    it "names the backend and what it sends" do
      use_ai_backend(:claude, enabled: false)
      get admin_settings_path
      expect(response.body).to include("Claude Haiku by Anthropic", "sent to Anthropic")

      use_ai_backend(:ollama, enabled: false)
      get admin_settings_path
      expect(response.body).to include("Ollama, model gemma3", "nothing leaves it")
    end

    it "saves both switches, AI off and file writing on by default" do
      use_ai_backend(:ollama, enabled: false)
      expect(Setting.instance).to have_attributes(ai_identification: false, write_corrections: true)

      patch admin_settings_path, params: { setting: { ai_identification: "1", write_corrections: "0" } }

      expect(response).to redirect_to(admin_settings_path)
      expect(Setting.instance).to have_attributes(ai_identification: true, write_corrections: false)
      expect(Setting.ai_identification?).to be(true)
    end

    it "keeps the reading assistant off the page while no feature uses it" do
      stub_const("ReadingAssistant::USES", [])
      use_ai_backend(:claude, enabled: false)
      get admin_settings_path
      expect(response.body).not_to include("Reading assistant")
    end

    describe "reading assistant, with a feature that uses it" do
      around do |example|
        I18n.backend.store_translations(:en, admin: { settings: { show: { assistant: { uses: { recap: "Story so far" } } } } })
        example.run
      ensure
        I18n.reload!
      end

      before { stub_const("ReadingAssistant::USES", %i[ recap ]) }

      it "says plainly that text goes to Anthropic, and takes both boxes" do
        use_ai_backend(:claude, enabled: false)
        get admin_settings_path
        expect(response.body).to include("Used for: Story so far.", "is sent to Anthropic. Without this confirmation")

        patch admin_settings_path, params: { setting: { reading_assistant: "1", reading_assistant_cloud: "0" } }
        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.body).to include("must be ticked to use the reading assistant with Claude")
        expect(Setting.instance).not_to be_reading_assistant

        patch admin_settings_path, params: { setting: { reading_assistant: "1", reading_assistant_cloud: "1" } }
        expect(Setting).to be_reading_assistant
      end

      it "asks for no confirmation with a local model, and is disabled without a backend" do
        use_ai_backend(:ollama, enabled: false)
        get admin_settings_path
        expect(response.body).to include("Used for: Story so far.")
        expect(response.body).not_to include("Book text leaves your server")

        use_ai_backend(nil)
        get admin_settings_path
        expect(Nokogiri::HTML(response.body).at_css("input[type=checkbox]#setting_reading_assistant")["disabled"]).to be_present
        expect(response.body).to include("Set up an AI backend first")
      end
    end

    describe "public address" do
      after { Snugread::PublicUrl.current = nil }

      it "asks for SNUGREAD_URL when it is not set" do
        get admin_settings_path
        expect(response.body).to include("Public address", "Set SNUGREAD_URL")
      end

      it "shows the configured address and warns when the page is reached on another host" do
        Snugread::PublicUrl.current = Snugread::PublicUrl.from_env("SNUGREAD_URL" => "https://books.example.test")
        get admin_settings_path
        expect(response.body).to include("https://books.example.test", "Different address")

        get admin_settings_path, headers: { "Host" => "books.example.test" }
        expect(response.body).to include("https://books.example.test")
        expect(response.body).not_to include("Different address")
      end
    end

    it "lists the dictionaries of the server with their state, and asks before words leave it", :dictionaries do
      get admin_settings_path
      expect(response.body).to include("No dictionary found", "storage/dictionaries", "sent to Wiktionary, a public website")

      build_stardict(dictionaries_root.join("en/words.ifo"), { "cat" => "Purrs" }, name: "Words <b>")
      build_stardict(dictionaries_root.join("other/broken.ifo"), { "cat" => "Purrs" }, name: "Broken").sub_ext(".dict").delete
      expect { get admin_settings_path }.to have_enqueued_job(DictionaryIndexJob)
      DictionaryIndexJob.perform_now
      get admin_settings_path
      expect(response.body).to include("Words &lt;b&gt;", "1 word", "English", "Ready", "Broken", "The .idx or .dict file is missing", "Every book", "Cannot be used")

      patch admin_settings_path, params: { setting: { wiktionary_lookup: "1" } }
      expect(Setting.instance).to be_wiktionary_lookup
    end

    it "says how far search by meaning is, and what keeps it waiting" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      use_embeddings
      books = create_list(:book, 2, status: "ready", title: "Emma", search_indexed_at: Time.current)
      BookMeaning.describe([ books.first ])
      get admin_settings_path
      expect(response.body).to include("Search by meaning: 1 of 2 books read so far", "embeddinggemma", "finding a book by what it is about")

      read_meanings
      get admin_settings_path
      expect(response.body).to include("Search by meaning: ready, 2 books")

      Rails.cache.write(MeaningIndexJob::PROBLEM, "unknown_model")
      get admin_settings_path
      expect(response.body).to include("ollama pull embeddinggemma")
    end

    it "says what search by meaning reads before it is on, and nothing without a model for it" do
      use_embeddings
      Setting.instance.update!(reading_assistant: false)
      get admin_settings_path
      expect(response.body).to include("the description and the first page of every book")

      ENV.delete("OLLAMA_EMBED_MODEL")
      get admin_settings_path
      expect(response.body).not_to include("Search by meaning", "library map")
    end
  end
end
