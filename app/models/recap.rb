# What the reading assistant wrote about one step of a book (Books::RecapPlan): chapter, what happens in the
# chapter up to there, and story, everything since the beginning. Both blank when the model had nothing to say.
# Shared by everyone who has read that text to its end; one that covers part of a section being read belongs to
# its user. Never read one without a digest taken from Books::ReadText. Dropped when the text of the book changes.
# == Schema Information
#
# Table name: recaps
#
#  id         :integer          not null, primary key
#  chapter    :text
#  digest     :string(64)       not null
#  story      :text
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer
#
# Indexes
#
#  index_recaps_on_book_id_and_digest  (book_id,digest) UNIQUE
#  index_recaps_on_user_id             (user_id)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class Recap < ApplicationRecord
  belongs_to :book
  belongs_to :user, optional: true

  validates :digest, presence: true, uniqueness: { scope: :book_id }

  # Recaps of the steps for this user, by step digest.
  def self.for(book:, user:, steps:)
    found = where(book:, digest: steps.flat_map { [ _1.digest, key(_1, user) ] }).index_by(&:digest)
    steps.to_h { |step| [ step.digest, (found[step.digest] if step.complete) || found[key(step, user)] ] }.compact
  end

  def self.keep!(book:, user:, step:, chapter:, story:)
    digest = step.complete ? step.digest : key(step, user)
    create_or_find_by!(book:, digest:) { _1.assign_attributes(user: (user unless step.complete), chapter:, story:) }
  end

  # The user's own recaps: those of a section now read to its end serve everyone, those of a text this user is no
  # longer past are dropped.
  def self.settle(book:, user:, steps:)
    own = where(book:, user:).to_a
    return if own.empty?

    by_key = steps.index_by { key(_1, user) }
    own.each do |recap|
      step = by_key[recap.digest]
      if step.nil? || (step.complete && exists?(book:, digest: step.digest)) then recap.destroy!
      elsif step.complete then recap.update!(user: nil, digest: step.digest)
      end
    end
  end

  def self.key(step, user) = Digest::SHA256.hexdigest("#{step.digest}\nuser #{user.id}")
  private_class_method :key
end
