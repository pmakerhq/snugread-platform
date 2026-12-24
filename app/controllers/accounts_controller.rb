class AccountsController < ApplicationController
  before_action :set_user

  def edit
  end

  def update
    changes = params.expect(user: [ :locale, :name ])
    changes[:locale] = nil if changes[:locale].blank? && changes.key?(:locale)
    if @user.update(changes)
      # Redirect so the next page renders in the newly chosen language.
      redirect_to edit_account_path, notice: t(".updated", locale: @user.locale&.to_sym || preferred_locale)
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private
    def set_user
      @user = Current.user
    end
end
