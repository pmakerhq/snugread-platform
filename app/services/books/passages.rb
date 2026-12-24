module Books
  # The places of a text that write a name: the sentences around each mention, in order. Mentions close to each
  # other share a passage, so no sentence is given twice. Nothing outside the text is ever added.
  class Passages
    BEFORE = 200
    AFTER = 320
    ENOUGH = 140 # after the name, before stopping at the end of a sentence

    def self.pattern(spellings)
      names = spellings.sort_by { -_1.length }.map { |name| name.split.map { Regexp.escape(_1).sub(/\\\.\z/, "\\.?") }.join('\s+') }
      # Scripts without capital letters are often written without spaces: no word boundary to rely on.
      cased = spellings.any? { _1.match?(/\p{Lu}|\p{Ll}/) }
      cased ? /(?<![\p{L}\p{M}])(?:#{names.join("|")})(?![\p{L}\p{M}])/ : /#{names.join("|")}/
    end

    def initialize(text, pattern)
      @text = text
      @pattern = pattern
    end

    def call
      passages = []
      finish = 0
      while (match = @pattern.match(@text, finish))
        start = start_before(match.begin(0), finish)
        finish = finish_after(match.end(0))
        passages << cut(start, finish)
      end
      passages
    end

    private

    def start_before(at, floor)
      from = [ at - BEFORE, floor ].max
      before = @text[from...at]
      ending = before.rindex(Sentences::ENDS)
      return from + Sentences::ENDS.match(before, ending).end(0) if ending
      return from if from == floor

      from + (before.index(/\s/) || 0)
    end

    def finish_after(at)
      ending = Sentences::ENDS.match(@text, at)
      ending = Sentences::ENDS.match(@text, ending.end(0)) || ending if ending && ending.end(0) - at < ENOUGH
      return ending.end(0) if ending && ending.end(0) - at <= AFTER

      limit = [ at + AFTER, @text.length ].min
      limit == @text.length ? limit : at + (@text[at...limit].rindex(/\s/) || AFTER)
    end

    def cut(start, finish)
      passage = @text[start...finish].squish
      passage = "…#{passage}" if start.positive? && !@text[0...start].rstrip.match?(/(?:[.!?…]["”’»)\]]*|\n|[。！？][」』”]?)\z/)
      passage += "…" if finish < @text.length && !passage.match?(/(?:[.!?…]["”’»)\]]*|[。！？][」』”]?)\z/)
      passage
    end
  end
end
