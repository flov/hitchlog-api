json.extract! @comment, :body, :created_at
json.author do
  json.extract! @comment.user, :name, :username
  json.avatar_url @comment.user.display_avatar_url
end
