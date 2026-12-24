class ReadersController < ApplicationController
  # Book content is untrusted HTML rendered in blob: iframes, which inherit this policy: no script
  # (no blob: in script-src), no network beyond this origin. Its own style sheets are blob: too. frame_ancestors is not
  # :none, which Safari applies to these iframes: no book would open.
  content_security_policy only: :show do |policy|
    policy.default_src :self
    policy.script_src :self
    policy.worker_src :self
    policy.style_src :self, :unsafe_inline, :blob
    policy.img_src :self, :blob, :data
    policy.font_src :self, :blob, :data
    policy.media_src :self, :blob
    policy.connect_src :self, :blob
    policy.frame_src :blob
    policy.object_src :none
    policy.base_uri :none
    policy.form_action :self
    policy.frame_ancestors :self
  end

  before_action :set_book

  def show
    Dictionaries.prepare
    @progress = Current.user.reading_progresses.find_by(book: @book)
    @bookmarks = Current.user.bookmarks.where(book: @book).in_reading_order.to_a
    # A bookmark deep link opens there instead of at the saved position (404 for another user's bookmark).
    @opened_bookmark = Current.user.bookmarks.where(book: @book).find(params[:bookmark]) if params[:bookmark].present?
    # So does a highlight link.
    opened_highlight = Current.user.annotations.where(book: @book).find(params[:highlight]) if params[:highlight].present?
    # And the link of a note another reader shared, if the user may have it (SharedNotes). Otherwise it says nothing: a
    # note that waits further on, a withdrawn one and an unknown one all open at the saved position.
    if params[:shared_note].present?
      no_store
      opened_note = SharedNotes.new(book: @book, user: Current.user).to_a.find { _1.id == params[:shared_note] }
    end
    @resume_locator = @opened_bookmark&.locator || opened_highlight&.locator || opened_note&.locator || @progress&.locator || {}
    @resume_percentage = @opened_bookmark ? @opened_bookmark.locator.dig("locations", "totalProgression").to_f : @progress&.percentage.to_f
    # "Story so far" and "Characters" need the text of the book. A link to a place is not someone coming back, and nobody
    # is there when a browser fetches the page to keep it (app/javascript/offline/copies.js).
    @recall = @book.sections.exists?
    @offer_recap = @recall && params[:keep].blank? && @opened_bookmark.nil? && opened_highlight.nil? && opened_note.nil? && @progress&.claim_recap_offer
    @finished = Books::ReadText.new(book: @book, user: Current.user).finished?
    if @book.comic?
      render :comic, layout: "reader"
    elsif @book.format_pdf?
      # PDF.js runs its parser in a worker loaded from this origin (blob: kept for its fallbacks).
      request.content_security_policy.worker_src :self, :blob
      render :pdf, layout: "reader"
    else
      @pace = ReadingPace.new(Current.user)
      @audiobook_url = book_audiobook_path(@book) if @book.audiobook&.playable?
      render layout: "reader"
    end
  end

  private
    def set_book
      @book = Book.browsable.find(params[:book_id])
    end
end
