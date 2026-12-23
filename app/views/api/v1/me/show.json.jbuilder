json.(Current.user, :id, :email_address, :role)
json.locale Current.user.locale || I18n.default_locale
json.automatic_locale Current.user.locale.nil?
