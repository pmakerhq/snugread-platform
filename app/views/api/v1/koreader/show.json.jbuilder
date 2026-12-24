credential = Current.user.koreader_credential
json.enabled credential.present?
json.server_address @address.to_s
json.username Current.user.email_address
json.password @password if @password
json.password_created_at credential&.updated_at
json.last_used_at credential&.last_used_at
json.last_device credential&.last_device
