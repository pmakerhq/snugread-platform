require "rails_helper"

RSpec.describe "Annotations" do
  let(:user) { create(:user) }
  let(:book) { create(:book, status: "ready", title: "Emma", sort_title: "emma") }
  let(:headers) { { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" } }
  let(:locator) { build(:annotation).locator }

  def post_annotation(attributes, target: book)
    post book_annotations_path(target), params: attributes.to_json, headers: headers
  end

  it "redirects to sign-in when signed out" do
    create(:user)
    get book_annotations_path(book), headers: { "ACCEPT" => "application/json" }
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    describe "GET index" do
      it "lists only my annotations as JSON in reading order" do
        late = create(:annotation, user: user, book: book, locator: locator.deep_merge("locations" => { "totalProgression" => 0.9 }), note: "later")
        early = create(:annotation, user: user, book: book)
        create(:annotation, book: book)

        get book_annotations_path(book), headers: { "ACCEPT" => "application/json" }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.pluck("id")).to eq([ early.id, late.id ])
        expect(response.parsed_body.last).to include("color" => "yellow", "note" => "later", "text" => late.text, "locator" => late.locator)
      end

      it "renders the panel as HTML with the empty state" do
        get book_annotations_path(book, panel: 1)
        expect(response.body).to include("No highlights yet. Select text to highlight it.")
        expect(response.body).not_to include("Export (Markdown)")
      end

      it "renders the entries and the export link as HTML" do
        create(:annotation, user: user, book: book, note: "<b>mine</b>")
        get book_annotations_path(book, panel: 1)

        expect(response.body).to include("the sea began to roar", "Export (Markdown)", "&lt;b&gt;mine&lt;/b&gt;")
        expect(response.body).to include("data-action=\"reader-annotations#remove\"")
      end

      it "is empty for a PDF" do
        pdf = create(:book, format: "pdf", status: "ready")
        get book_annotations_path(pdf), headers: { "ACCEPT" => "application/json" }
        expect(response.parsed_body).to eq([])
      end
    end

    describe "highlights made offline" do
      let(:uuid) { SecureRandom.uuid }

      it "keeps their time and is created once when sent twice" do
        book.update!(created_at: 1.month.ago)
        2.times { post_annotation({ uuid:, text: "the sea", color: "blue", locator:, created_at: 2.days.ago.iso8601 }) }

        expect(response.parsed_body).to include("uuid" => uuid, "color" => "blue")
        expect(user.annotations.sole.created_at).to be_within(5.seconds).of(2.days.ago)
      end

      it "refuses a wrong time" do
        post_annotation({ uuid:, text: "the sea", color: "blue", locator:, created_at: "yesterday" })
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "are changed and deleted by their uuid, never someone else's" do
        mine = create(:annotation, user:, book:, uuid:)
        other = create(:annotation, book:, uuid: SecureRandom.uuid)
        patch "/books/#{book.id}/annotations/#{uuid}", params: { color: "pink" }.to_json, headers: headers
        expect(mine.reload.color).to eq("pink")

        [ uuid, other.uuid ].each { |id| delete "/books/#{book.id}/annotations/#{id}", headers: headers }
        expect(response).to have_http_status(:not_found)
        expect(Annotation.all).to eq([ other ])
      end

      it "keeps both notes when another device changed the note since" do
        annotation = create(:annotation, user:, book:, note: "from the tablet")
        2.times { patch book_annotation_path(book, annotation), params: { note: "from the train", previous_note: nil }.to_json, headers: headers }
        expect(annotation.reload.note).to eq("from the tablet\n\nfrom the train")

        patch book_annotation_path(book, annotation), params: { note: "both", previous_note: annotation.note }.to_json, headers: headers
        expect(annotation.reload.note).to eq("both")
      end
    end

    describe "GET index.md" do
      it "exports my annotations as an escaped Markdown download" do
        author = Author.for_name("Jane Austen")
        book.book_authors.create!(author: author, position: 0)
        create(:annotation, user: user, book: book, text: "# not a heading\nsecond *line*", note: "see [1] and _this_", color: "green")
        create(:annotation, book: book, text: "someone else's excerpt")

        get book_annotations_path(book, format: :md)

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq("text/markdown")
        expect(response.headers["Content-Disposition"]).to include("attachment", "emma-annotations.md")
        expect(response.body).to include("# Emma", "Jane Austen", "## Chapter 1", "> \\# not a heading", "> second \\*line\\*", "Note: see \\[1\\] and \\_this\\_", "Color: Green")
        expect(response.body).not_to include("someone else")
      end
    end

    describe "POST create" do
      it "creates a highlight for me" do
        post_annotation({ text: "the sea", color: "blue", locator: locator, note: "nice" })

        expect(response).to have_http_status(:created)
        expect(response.parsed_body).to include("color" => "blue", "note" => "nice", "locator" => locator)
        expect(user.annotations.sole).to have_attributes(book: book, text: "the sea")
      end

      it "defaults to yellow and ignores the user id param" do
        other = create(:user)
        post_annotation({ text: "the sea", locator: locator, user_id: other.id })

        expect(response).to have_http_status(:created)
        expect(user.annotations.sole.color).to eq("yellow")
      end

      it "refuses an unknown color or a locator without a range" do
        post_annotation({ text: "the sea", color: "red", locator: locator })
        expect(response).to have_http_status(:unprocessable_content)

        post_annotation({ text: "the sea", locator: { "href" => "a.xhtml" } })
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body["errors"]).to be_present
      end

      it "refuses PDF and comic books with 422" do
        pdf = create(:book, format: "pdf", status: "ready")
        post_annotation({ text: "the sea", locator: locator }, target: pdf)

        expect(response).to have_http_status(:unprocessable_content)
        expect(Annotation.count).to eq(0)
      end

      it "answers 422 on malformed JSON" do
        post book_annotations_path(book), params: "{nope", headers: headers
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    describe "PATCH update and DELETE destroy" do
      let!(:annotation) { create(:annotation, user: user, book: book) }

      it "changes the color and the note only" do
        patch book_annotation_path(book, annotation), params: { color: "pink", note: "why", text: "tampered", locator: { href: "x" } }.to_json, headers: headers

        expect(response).to have_http_status(:ok)
        expect(annotation.reload).to have_attributes(color: "pink", note: "why", text: "the sea began to roar")
        expect(annotation.locator["href"]).to eq("OEBPS/ch1.xhtml")
      end

      it "rejects an invalid color" do
        patch book_annotation_path(book, annotation), params: { color: "red" }.to_json, headers: headers
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "deletes" do
        expect { delete book_annotation_path(book, annotation), headers: headers }.to change(Annotation, :count).by(-1)
        expect(response).to have_http_status(:no_content)
      end

      it "returns 404 for another user's annotation" do
        foreign = create(:annotation, book: book)

        patch book_annotation_path(book, foreign), params: { color: "pink" }.to_json, headers: headers
        expect(response).to have_http_status(:not_found)
        delete book_annotation_path(book, foreign), headers: headers
        expect(response).to have_http_status(:not_found)
        expect(foreign.reload.color).to eq("yellow")
      end
    end
  end
end
