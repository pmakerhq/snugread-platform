# The audiobook of a book on its page: what it is, how well it follows the text, and for admins the choice of another one
# and the matching of its sentences. Nothing without one, except for an admin who has audiobooks to attach.
class AudiobookPanelComponent < ApplicationComponent
  attr_reader :book, :audiobook, :alignment

  def initialize(book:, admin:)
    @book = book
    @admin = admin
    @audiobook = book.audiobook
    @alignment = audiobook&.alignment
  end

  def render? = book.reflowable? && !book.failed? && (audiobook || offer?)
  def admin? = @admin
  def offer? = admin? && audiobook.nil? && Audiobook.attachable.exists?

  def details
    [ audiobook.author, (helpers.stats_duration(audiobook.duration) if audiobook.duration), t("audiobooks.panel.chapters", count: audiobook.chapters.size) ].compact_blank.join(", ")
  end

  # What a reader should expect.
  def precision
    if !audiobook.playable? then t("audiobooks.panel.preparing")
    elsif alignment&.done? then t("audiobooks.panel.sentence")
    else t("audiobooks.panel.estimate")
    end
  end

  def match? = admin? && audiobook.playable? && Setting.transcription? && !alignment&.done? && !alignment&.working?
  def suggest_server? = admin? && audiobook.playable? && !Setting.transcription? && alignment.nil?

  def expected
    times = AudiobookAlignment.expected_seconds(audiobook).map { helpers.stats_duration([ _1, 60 ].max) }
    times.one? ? t("audiobooks.panel.expected", time: times.first) : t("audiobooks.panel.expected_between", shortest: times.first, longest: times.last)
  end

  def left
    seconds = alignment.seconds_left
    seconds ? t("audiobooks.panel.left", time: helpers.stats_duration([ seconds, 60 ].max)) : t("audiobooks.panel.starting")
  end
end
