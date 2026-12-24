module Books
  # How the text a user has read is summed up: chapter by chapter, in steps small enough for a local model, each
  # building on the one before. A step is known by a digest of all the text up to its end, so a recap is only
  # ever found by someone who has read exactly that text, and a changed text finds none.
  class RecapPlan
    # With the instructions, the recap so far and the answer, a step fits a context of 8,192 tokens.
    STEP = 10_000
    # Less text than this is not worth a step: it joins the next one.
    SHORT = 1_500
    # Part of the digests: a new version of the prompts writes the recaps again.
    VERSION = "1".freeze

    # complete: false when it holds text of the section being read: such a recap belongs to one user.
    Step = Data.define(:text, :digest, :complete)
    Chapter = Data.define(:title, :href, :complete, :steps)

    # sections: those of Books::ReadText#prose
    def initialize(sections)
      @sections = sections
    end

    # Chapters read, in order. The last ones may have no step yet: too little of them was read.
    def chapters = @chapters ||= build

    def steps = chapters.flat_map(&:steps)

    private

    def build
      digest = VERSION
      groups.map do |sections|
        titled = sections.reverse.find { _1.title.present? && long?(_1) } || sections.find { _1.title.present? }
        steps = slices(sections).map do |text, complete|
          digest = Digest::SHA256.hexdigest("#{digest}\n#{text}")
          Step.new(text:, digest:, complete:)
        end
        Chapter.new(title: titled&.title, href: (titled || sections.first).href, complete: sections.all?(&:complete), steps:)
      end
    end

    # A title page or a dedication goes with what follows, a section without a title with the chapter before it.
    # A book without any title is cut by length.
    def groups
      titles = @sections.any? { _1.title.present? }
      @sections.each_with_object([]) do |section, groups|
        last = groups.last
        length = last&.sum { _1.text.length }
        joins = last && (length < SHORT || (titles ? section.title.blank? : length < STEP))
        joins ? last << section : groups << [ section ]
      end
    end

    def long?(section) = section.text.length >= SHORT

    # [ [ text, whether it only holds sections read to their end ] ]
    def slices(sections)
      text = sections.map(&:text).join("\n")
      complete = sections.last.complete ? text.length : text.length - sections.last.text.length
      slices = []
      at = 0
      while text.length - at >= SHORT
        left = text.length - at
        length = left < STEP + SHORT ? left : length_of_step(text[at, STEP + 1])
        at += length
        slices << [ text[at - length, length], at <= complete ]
      end
      slices
    end

    # A step stops at the end of a sentence.
    def length_of_step(text) = Sentences.first(text, STEP).delete_suffix("…").length
  end
end
