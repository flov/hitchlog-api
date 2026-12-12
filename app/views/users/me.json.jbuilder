json.partial! "users/user", user: @user
json.email @user.email
json.has_uploaded_avatar @user.avatar.present?
