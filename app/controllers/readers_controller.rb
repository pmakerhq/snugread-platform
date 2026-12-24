class ReadersController < ApplicationController
  # Book content is untrusted HTML rendered in blob: iframes, which inherit this policy: no script
  # (no blob: in script-src), no network beyond this origin.
  content_security_policy only: :show do |policy|
    policy.default_src :self
    policy.script_src :self
    policy.worker_src :self
    policy.style_src :self, :unsafe_inline
    policy.img_src :self, :blob, :data
    policy.font_src :self, :blob, :data
    policy.media_src :self, :blob
    policy.connect_src :self, :blob
    policy.frame_src :blob
    policy.object_src :none
    policy.base_uri :none
    policy.form_action :self
    policy.frame_ancestors :none
  end

  CFI_PARAM = /\Aepubcfi\([\w\/:!,\[\]\-.~^%=;]{1,2000}\)\z/

  before_action :set_book

  def show
    Dictionaries.prepare
    @progress = Current.user.reading_progresses.find_by(book: @book)
    @bookmarks = Current.user.bookmarks.where(book: @book).in_reading_order.to_a
    # A bookmark deep link opens there instead of at the saved position (404 for another user's bookmark).
    @opened_bookmark = Current.user.bookmarks.where(book: @book).find(params[:bookmark]) if params[:bookmark].present?
    # A highlight link opens the book at its place, ahead of the saved position.
    cfi_locator = params[:cfi].to_s.match?(CFI_PARAM) ? { "locations" => { "cfi" => params[:cfi] } } : nil
    @resume_locator = @opened_bookmark&.locator || cfi_locator || @progress&.locator || {}
    @resume_percentage = @opened_bookmark ? @opened_bookmark.locator.dig("locations", "totalProgression").to_f : @progress&.percentage.to_f
    # "Story so far" and "Characters" need the text of the book. A link to a place is not someone coming back, and nobody
    # is there when a browser fetches the page to keep it (app/javascript/offline/copies.js).
    @recall = @book.sections.exists?
    @offer_recap = @recall && params[:keep].blank? && @opened_bookmark.nil? && cfi_locator.nil? && @progress&.claim_recap_offer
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
