class AddOnboardingToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :onboarded_at, :datetime
    add_column :users, :reading_theme, :string
    add_column :users, :reading_font, :string

    # Users that exist before this feature are not sent through onboarding.
    safety_assured { execute "UPDATE users SET onboarded_at = CURRENT_TIMESTAMP" }
  end

  def down
    remove_column :users, :onboarded_at
    remove_column :users, :reading_theme
    remove_column :users, :reading_font
  end
end
