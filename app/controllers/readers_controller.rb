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

  before_action :set_book

  def show
    return render :unsupported, status: :unprocessable_content unless @book.reflowable? || @book.format_pdf?

    @progress = Current.user.reading_progresses.find_by(book: @book)
    if @book.format_pdf?
      # PDF.js runs its parser in a worker loaded from this origin (blob: kept for its fallbacks).
      request.content_security_policy.worker_src :self, :blob
      render :pdf, layout: "reader"
    else
      render layout: "reader"
    end
  end

  private
    def set_book
      @book = Book.browsable.find(params[:book_id])
    end
end
