json.user { json.partial! "api/v1/admin/users/user", user: @user }
json.invitation_url @invitation_url
json.can_send_email Snugread.mail_configured?
