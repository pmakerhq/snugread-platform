class ReaderSettingsController < ApplicationController
  def update
    if Current.user.update(params.expect(reader_settings: %i[ font font_size theme margins ]))
      respond_to do |format|
        format.json { head :no_content }
        format.html { redirect_back fallback_location: root_path }
      end
    else
      respond_to do |format|
        format.json { render json: { errors: Current.user.errors.full_messages }, status: :unprocessable_content }
        format.html { head :unprocessable_content }
      end
    end
  end
end
