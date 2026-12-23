# The review queue also held AI answers identical to the book's metadata: they are dropped, once.
class ClearUselessReviews < ActiveRecord::Migration[8.1]
  def up
    Books::Review.clear_useless
  end

  def down
  end
end
