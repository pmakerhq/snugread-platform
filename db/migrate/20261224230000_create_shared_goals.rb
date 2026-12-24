# Reading together (docs/v2.md, section 11): the name other readers see, notes their author shares, and a stopping point
# several readers agree on. Nothing that exists is shared: every new column starts empty.
class CreateSharedGoals < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :name, :string, limit: 40

    # Present on a shared note only. It is also the id other readers know it by: row ids would tell how many
    # highlights were made in between.
    add_column :annotations, :share_token, :string, limit: 22
    add_index :annotations, :share_token, unique: true

    create_table :shared_goals do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.decimal :percentage, precision: 5, scale: 4, null: false
      t.integer :page
      t.string :title

      t.timestamps

      t.index %i[ user_id book_id ], unique: true
    end

    # reached: a yes or no, without a date, so that nothing more can ever be told.
    create_table :shared_goal_members do |t|
      t.references :shared_goal, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :status, null: false
      t.boolean :reached, null: false, default: false

      t.timestamps

      t.index %i[ shared_goal_id user_id ], unique: true
    end
  end
end
