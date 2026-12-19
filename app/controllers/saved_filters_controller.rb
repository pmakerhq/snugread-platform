# Private to their owner: every lookup goes through Current.user so other users get a 404.
class SavedFiltersController < ApplicationController
  before_action :set_saved_filter, only: %i[ show update destroy ]

  def index
    @saved_filters = Current.user.saved_filters.order(Arel.sql("name COLLATE NOCASE, id"))
  end

  def show
    redirect_to books_path(@saved_filter.params)
  end

  def create
    @filter = BookFilter.new(params[:filter])
    @saved_filter = Current.user.saved_filters.new(saved_filter_params.merge(params: @filter.to_params))
    if @saved_filter.save
      redirect_to books_path(@saved_filter.params), notice: t(".created")
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @saved_filter.update(saved_filter_params)
      redirect_to saved_filters_path, notice: t(".updated")
    else
      @saved_filters = Current.user.saved_filters.order(Arel.sql("name COLLATE NOCASE, id"))
      render :index, status: :unprocessable_content
    end
  end

  def destroy
    @saved_filter.destroy
    redirect_to saved_filters_path, notice: t(".destroyed")
  end

  private
    def set_saved_filter
      @saved_filter = Current.user.saved_filters.find(params[:id])
    end

    def saved_filter_params
      params.expect(saved_filter: :name)
    end
end
