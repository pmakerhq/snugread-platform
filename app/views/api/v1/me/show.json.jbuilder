json.(Current.user, :id, :email_address, :role, :name)
json.locale I18n.locale
json.automatic_locale Current.user.locale.nil?
