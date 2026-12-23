json.(user, :id, :email_address, :role)
json.disabled user.disabled?
json.created_at user.created_at.iso8601(3)
