# Top of the home page: one book for tonight with the reason, and "How long do you have?" with what fits.
# See docs/design-system/components/Tonight.md.
class TonightComponent < ApplicationComponent
  # minutes: the chosen time, one of Tonight::Fits::CHOICES. focus: the suggestion was just replaced, so the button
  # that asked for another one keeps the keyboard focus.
  def initialize(tonight:, minutes: nil, heading: :h2, focus: false, **html_options)
    @tonight = tonight
    @minutes = minutes
    @heading = heading
    @focus = focus
    @html_options = html_options
  end

  def render? = suggestion.present? || tonight.refused?

  private
    attr_reader :tonight, :minutes

    def suggestion = tonight.suggestion
    def fits = @fits ||= tonight.fits(minutes)
    def title_of(book) = book.title.presence || File.basename(book.relative_path, ".*")

    def duration(count)
      count < 60 ? t("book_length.minutes", count:) : t("tonight.an_hour")
    end
end
