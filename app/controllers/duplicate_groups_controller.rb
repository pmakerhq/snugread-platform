class DuplicateGroupsController < ApplicationController
  include Pagy::Method

  before_action :require_admin
  before_action :set_group, only: %i[ show keep keep_only ignore reopen ]

  def index
    @tab = params[:tab] == "resolved" ? "resolved" : "open"
    groups = tab_scope(@tab)
    @counts = counts
    @pagy, @groups = pagy(:offset, groups.includes(:kept_book).order(updated_at: :desc, id: :desc), limit: 10)
    @last_run_at = Rails.cache.read(DuplicateDetectionJob::LAST_RUN_CACHE_KEY)
  end

  def show; end

  def keep
    book = @group.books.find_by(id: params[:book_id])
    return head :unprocessable_content unless book

    tab = list_tab
    @group.keep!(book, Current.user)
    resolved t(".kept", title: book.title.presence || book.relative_path), tab
  end

  # Explicit, never automatic: keeps one book and moves the other members to the trash. Books of a
  # read-only library stay where they are.
  def keep_only
    book = @group.books.find_by(id: params[:keep_book_id])
    return head :unprocessable_content unless book

    tab = list_tab
    others = @group.books.where.not(id: book.id).includes(:library).to_a
    @group.keep!(book, Current.user)
    skipped = others.count do |other|
      Trash.move!(other, by: Current.user)
      false
    rescue Trash::Refused, FileBackups::Error, SystemCallError
      true
    end
    message = t(".trashed", title: book.title.presence || book.relative_path, count: others.size - skipped)
    message = "#{message} #{t(".skipped", count: skipped)}" if skipped.positive?
    resolved message, tab, tone: skipped.positive? ? :warning : :success
  end

  def ignore
    tab = list_tab
    @group.ignore!(Current.user)
    resolved t(".ignored"), tab
  end

  def reopen
    tab = list_tab
    @group.reopen!
    resolved t(".reopened"), tab
  end

  private
    def require_admin
      head :forbidden unless Current.user.admin?
    end

    def set_group
      @group = DuplicateGroup.find(params[:id])
    end

    def list_tab = @group.resolution_open? ? "open" : "resolved"

    def tab_scope(tab) = tab == "open" ? DuplicateGroup.resolution_open : DuplicateGroup.not_resolution_open

    def counts = { "open" => tab_scope("open").count, "resolved" => tab_scope("resolved").count }

    # Turbo drops the group, refreshes the tab counts, swaps in the empty state when the list is
    # empty and shows a toast; the show page submits as a plain form.
    def resolved(message, tab, tone: :success)
      respond_to do |format|
        format.turbo_stream do
          streams = [
            turbo_stream.remove(helpers.dom_id(@group)),
            turbo_stream.replace("duplicate_tabs", partial: "duplicate_groups/tabs", locals: { tab: tab, counts: counts }),
            turbo_stream.append("toasts", renderable: Sr::ToastComponent.new(title: message, tone: tone))
          ]
          streams << turbo_stream.replace("duplicate_list", html: helpers.tag.div(render_to_string(partial: "duplicate_groups/empty", locals: { tab: tab, last_run_at: Rails.cache.read(DuplicateDetectionJob::LAST_RUN_CACHE_KEY) }).html_safe, id: "duplicate_list")) if tab_scope(tab).none?
          render turbo_stream: streams
        end
        format.html { redirect_to duplicate_groups_path, notice: message }
      end
    end
end
