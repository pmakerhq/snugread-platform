json.(Current.user, :id, :email_address, :role)
json.locale I18n.locale
json.automatic_locale Current.user.locale.nil?
