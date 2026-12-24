# Every highlight and note of the signed-in user in one page, its Markdown export, and the answers to those that
# come back on the home page (HighlightReturn). Annotations are written by AnnotationsController.
class HighlightsController < ApplicationController
  rate_limit to: 120, within: 1.minute, except: :index, by: -> { Current.user.id }, with: -> { head :too_many_requests }

  before_action :set_return, except: :index

  def index
    @search = HighlightSearch.new(Current.user, query: params[:words], book_id: params[:book_id])
    respond_to do |format|
      format.html do
        @pagy, @highlights = pagy(:offset, @search.relation.preload(book: [ :authors, { cover_attachment: :blob } ]), limit: 50)
        @counts = @search.counts(@highlights.map(&:book_id).uniq)
        @marked = @search.marked(@highlights)
      end
      format.md do
        export = AnnotationMarkdown.new(annotations: @search.by_title)
        send_data export.to_s, type: "text/markdown", filename: export.filename, disposition: :attachment
      end
    end
  end

  def keep
    @return.keep!
    answer
  end

  def dismiss
    @return.dismiss!
    answer
  end

  def restore
    @return.restore!
    answer
  end

  private
    def set_return
      @return = HighlightReturn.of(Current.user).find_by!(annotation_id: params[:id])
    end

    # The card says what will happen, in its place. Without JavaScript the page comes back without it.
    def answer
      card = Annotations::ReturnComponent.new(highlight_return: @return, focus: true)
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace(card.dom_id, card) }
        format.html { redirect_back_or_to root_path, notice: card.answer }
      end
    end
end
