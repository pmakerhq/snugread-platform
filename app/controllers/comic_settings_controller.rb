# Layout and direction of a comic, saved from the "Page layout" panel of the reader.
class ComicSettingsController < ApplicationController
  def update
    book = Book.browsable.comics.find(params[:book_id])
    ComicSetting.save_for!(user: Current.user, book:, **params.expect(comic_settings: [ :direction, :layout, { standalone_pages: [] } ]).to_h.symbolize_keys)
    head :no_content
  rescue ActiveRecord::RecordInvalid => error
    render json: { errors: error.record.errors.full_messages }, status: :unprocessable_content
  end
end
