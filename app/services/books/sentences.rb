module Books
  # Where sentences end in the plain text of a book, in the languages written with spaces.
  module Sentences
    # A point after one of these goes on: "Mr. Darcy".
    ENDS = /(?<!\bM|\bMr|\bMs|\bDr|\bSt|\bLt|\bSr|\bMrs|\bMme|\bCol|\bGen|\bSra|\bCapt|\bMlle|\bProf)[.!?…]["”’»)\]]*(?=\s|\z)|[。！？][」』”]?/

    module_function

    def split(text)
      sentences = []
      at = 0
      while (match = ENDS.match(text, at))
        sentences << text[at...match.end(0)].strip
        at = match.end(0)
      end
      sentences << text[at..].strip
      sentences.compact_blank
    end

    # The beginning of the text, up to `limit` characters, cut after a sentence, else between two words.
    def first(text, limit)
      return text if text.length <= limit

      head = text[0, limit]
      ending = head.rindex(ENDS)
      ending ? head[0...ENDS.match(head, ending).end(0)] : "#{head.sub(/\s+\S*\z/, "")}…"
    end

    # The end of the text, about `limit` characters, from the start of a sentence, else of a word.
    def last(text, limit)
      return text if text.length <= limit

      tail = text[-limit..]
      match = ENDS.match(tail)
      return tail[match.end(0)..].lstrip if match && match.end(0) < limit * 2 / 3

      "…#{tail.sub(/\A\S*\s+/, "")}"
    end
  end
end
