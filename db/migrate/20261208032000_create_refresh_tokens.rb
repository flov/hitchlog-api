class CreateRefreshTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :refresh_tokens do |t|
      t.integer :user_id, null: false
      t.string :token_digest, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.bigint :replaced_by_id
      t.string :user_agent
      t.string :ip
      t.timestamps
    end

    add_index :refresh_tokens, :token_digest, unique: true
    add_index :refresh_tokens, :user_id
    add_foreign_key :refresh_tokens, :users
    add_foreign_key :refresh_tokens, :refresh_tokens, column: :replaced_by_id, on_delete: :nullify
  end
end
