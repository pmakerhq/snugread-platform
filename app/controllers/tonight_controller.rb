# The Tonight section on its own: what its Turbo Frames load, and a page without JavaScript.
class TonightController < ApplicationController
  def show
    @tonight = Tonight.new(Current.user)
    @minutes = Tonight::Fits::CHOICES.find { _1.to_s == params[:minutes] }
  end
end
