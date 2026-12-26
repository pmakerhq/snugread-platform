# What readers of the instance share with each other: notes (SharedNotes) and stopping points (SharedGoal).
# Private by default, and never past the position of who looks. docs/decisions/0010-reading-together.md.
module ReadingTogether
  STREAM = :reading_together

  # Someone to share with. An instance with a single reader shows nothing of all this, nor does a demo.
  def self.available? = !Demo.enabled? && User.active.many?

  # Open pages of these users ask the server again. The message holds nothing: what each may see is decided when their
  # page asks, never when it is sent.
  def self.refresh(users)
    users.each { Turbo::StreamsChannel.broadcast_refresh_later_to(_1, STREAM) }
  end
end
