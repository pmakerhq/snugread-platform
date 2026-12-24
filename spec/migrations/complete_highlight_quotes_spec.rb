require "rails_helper"
require Rails.root.join("db/migrate/20261224100000_complete_highlight_quotes")

RSpec.describe CompleteHighlightQuotes do
  def annotation(text:, quote:, **locations)
    # Past the model, which completes the quotes of new highlights itself.
    create(:annotation, text: text).tap do |annotation|
      annotation.update_columns(updated_at: 1.day.ago, locator: {
        "href" => "OEBPS/ch1.xhtml", "locations" => { "progression" => 0.5, **locations.stringify_keys }, "text" => { "before" => "é ", "highlight" => quote, "after" => " <b>" }
      })
    end
  end

  it "completes the quotes cut by the web reader and leaves the others", :aggregate_failures do
    cfi = "epubcfi(/6/4!/4/2/18,/1:35,/1:52)"
    cut = annotation(text: "é" * 3_000, quote: "é" * 1_000, cfi: cfi)
    others = [ annotation(text: "the sea", quote: " the sea\n", cfi: cfi), annotation(text: "the whole sea", quote: "the sea") ]

    migration = described_class.new
    expect { migration.suppress_messages { migration.exec_migration(ActiveRecord::Base.connection, :up) } }.not_to change { others.map { _1.reload.attributes } }

    locator = cut.locator
    expect(cut.reload.locator).to eq(locator.merge("text" => locator["text"].merge("highlight" => "é" * 3_000)))
    expect(cut.updated_at).to be_within(1.minute).of(Time.current)
  end
end
