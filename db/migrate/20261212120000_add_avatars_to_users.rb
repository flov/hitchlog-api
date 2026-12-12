class AddAvatarsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :avatar, :string
    add_column :users, :google_avatar_url, :string
  end
end
