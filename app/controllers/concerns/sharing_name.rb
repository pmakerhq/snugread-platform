# Forms that share something ask for the name others will see, once (User#name).
module SharingName
  private
    def save_name
      Current.user.update!(name: params[:name].to_s) if params[:name].present?
    end
end
