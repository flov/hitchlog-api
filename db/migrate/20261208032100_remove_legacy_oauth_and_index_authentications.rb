class RemoveLegacyOauthAndIndexAuthentications < ActiveRecord::Migration[8.1]
  def up
    # Old Facebook login. Google links are the only rows this table will hold.
    execute "DELETE FROM authentications WHERE provider = 'facebook' OR user_id IS NULL"

    remove_column :users, :uid, :string
    remove_column :users, :provider, :string
    remove_column :users, :oauth_token, :string
    remove_column :users, :oauth_expires_at, :time

    change_column_null :authentications, :user_id, false
    change_column_null :authentications, :provider, false
    change_column_null :authentications, :uid, false
    add_index :authentications, [:provider, :uid], unique: true, name: "index_authentications_on_provider_and_uid"
    add_index :authentications, :user_id, name: "index_authentications_on_user_id"
    add_foreign_key :authentications, :users
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
