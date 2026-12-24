module ReadingAssistant
  # What a model wrote, made safe to show: plain text of a bounded length, without the sentences that carry a
  # link or name someone the text read so far does not. A model may know the book, and a book may hold
  # instructions meant for it.
  module Answer
    module_function

    # read: the text the reader has read. nil when nothing is left.
    def clean(text, limit:, read:, language: nil)
      plain = Extractors.plain_text(text.to_s.first(limit * 4)).to_s.gsub(/[[:cntrl:]]+/, " ").squish
      sentences = Books::Sentences.split(plain).reject { |sentence| link?(sentence) || stranger?(sentence, read, language) }
      Books::Sentences.first(sentences.join(" "), limit).presence
    end

    def link?(sentence) = sentence.match?(%r{\w://|\bwww\.}i)

    # ponytail: every German noun has a capital, so an unknown word there proves nothing; only the
    # instructions of the prompt protect German readers from what the model already knows.
    def stranger?(sentence, read, language)
      return false if language.to_s.downcase.start_with?("de")

      words = sentence.scan(/[\p{L}\p{M}]+(?:['’\-][\p{L}\p{M}]+)*,?/)
      words.each_with_index.any? do |word, index|
        next if !word.match?(/\A(?:\p{Ll}{1,2}['’])?\p{Lu}./) || (index.zero? && word.end_with?(","))

        name = Books::Names.clean(word)
        !written?(name, read, any_case: index.zero?) && !written?(name.delete_suffix("s"), read, any_case: index.zero?)
      end
    end

    def written?(word, read, any_case:)
      read.match?(/(?<![\p{L}\p{M}])#{Regexp.escape(word)}(?![\p{L}\p{M}])/.then { any_case ? Regexp.new(_1.source, Regexp::IGNORECASE) : _1 })
    end
  end
end
