module Books
  # The names of people in a text, found without a model, in any script that has capital letters. A word is a
  # name when it keeps its capital inside sentences, and a person's rather than a place's when a title comes
  # before it, someone speaks next to it, or articles and "in", "at", "near" rarely do. Titles, articles and
  # verbs are known in English, French, German, Spanish and Italian; other languages rely on capitals alone.
  #
  # Two people who share a name are never merged: with Mr. Bennet and Jane Bennet around, "Bennet" alone is a
  # name of its own, `shared` by both. Pure: no database, nothing but the texts it is given.
  #
  # ponytail: word lists and ratios, so a ship or a dog may pass for a person and an unusual name may be missed;
  # any selected word can still be looked up. A trained tagger would need a model per language.
  class Names
    # label: as the text writes it most. full: a longer form of it, if any. spellings: every way the person is
    # written. mentions: how many times. recent: named in the last pages. shared: labels of those who share it.
    # listed: worth a line in a list of characters.
    Name = Data.define(:label, :full, :spellings, :mentions, :recent, :shared, :listed)

    TITLES = {
      "mr" => %w[ mr mister ], "mrs" => %w[ mrs ], "miss" => %w[ miss ms ], "sir" => %w[ sir ], "lady" => %w[ lady ], "lord" => %w[ lord ],
      "dr" => %w[ dr doctor docteur doktor doctora ], "professor" => %w[ professor prof professeur ], "captain" => %w[ captain capt capitaine capitán ],
      "colonel" => %w[ colonel col coronel ], "general" => %w[ general général ], "major" => %w[ major ], "lieutenant" => %w[ lieutenant lt ],
      "sergeant" => %w[ sergeant sgt sergent ], "inspector" => %w[ inspector inspecteur ], "count" => %w[ count comte graf conde ],
      "countess" => %w[ countess comtesse gräfin condesa ], "prince" => %w[ prince prinz príncipe ], "princess" => %w[ princess princesse prinzessin princesa ],
      "king" => %w[ king roi könig rey ], "queen" => %w[ queen reine königin reina ], "duke" => %w[ duke duc duque ], "duchess" => %w[ duchess duchesse duquesa ],
      "baron" => %w[ baron ], "marquis" => %w[ marquis marqués ], "father" => %w[ father père ], "mother" => %w[ mother mère ],
      "brother" => %w[ brother frère ], "sister" => %w[ sister sœur ], "aunt" => %w[ aunt tante ], "uncle" => %w[ uncle oncle onkel ],
      "m" => %w[ m monsieur ], "mme" => %w[ mme madame ], "mlle" => %w[ mlle mademoiselle ], "herr" => %w[ herr herrn ], "frau" => %w[ frau ], "fräulein" => %w[ fräulein ],
      "don" => %w[ don ], "doña" => %w[ doña ], "señor" => %w[ señor sr ], "señora" => %w[ señora sra ], "konsul" => %w[ konsul ], "senator" => %w[ senator ], "pastor" => %w[ pastor ], "signor" => %w[ signor signore ], "signora" => %w[ signora ]
    }.flat_map { |title, words| words.map { [ _1, title ] } }.to_h.freeze
    ABBREVIATED = %w[ mr mrs ms dr prof capt col lt sgt m mme mlle sr sra ].freeze # a point ends no sentence there
    # "Mrs. John Dashwood" is not John Dashwood.
    MARRIED = %w[ mrs mme frau señora signora ].freeze
    # A title only with its capital: "her sister Jane" names Jane.
    KIN = %w[ father mother brother sister aunt uncle frère sœur tante oncle ].freeze

    PARTICLES = %w[ de du des del della di da dos la le van von der den ].to_set.freeze
    ARTICLES = %w[ the a an this these le la les un une des du au aux el los las una al il lo gli i der die das dem den des ein eine einen einem einer im am vom zum zur ins beim ].to_set.freeze
    PERSONAL_A = %w[ es it pt ].freeze # "vio a Rocinante": no article there
    PLACES = %w[ in at near into across à en dans vers nach aus ].to_set.freeze
    SPEECH = %w[
      said says cried replied asked answered exclaimed added whispered continued repeated returned observed thought
      dit cria répondit demanda reprit murmura ajouta répliqua fit pensa disait
      sagte fragte rief antwortete meinte dachte erwiderte sprach
      dijo respondió preguntó replicó exclamó pensó añadió disse rispose chiese сказал сказала спросил спросила
    ].to_set.freeze
    NOT_PEOPLE = %w[
      god dieu dios gott dio heaven bible chapter chapitre kapitel capítulo volume tome book ladyship lordship majesty
      monday tuesday wednesday thursday friday saturday sunday january february march april june july august september october november december
      english french german spanish italian latin greek
      sie ihr ihre ihnen ihrer sire majesté majestad excellence excelencia project gutenberg
    ].to_set.freeze

    TOKEN = /[\p{L}\p{M}]+(?:['’\-][\p{L}\p{M}]+)*|[^\p{L}\p{M}\s]|\n/
    LETTER = /\A[\p{L}\p{M}]/
    CAPITAL = /\A\p{Lu}/
    ELISION = /\A(?:[ldjmtsnc]|qu|jusqu|lorsqu|puisqu|quoiqu|dell|all|un)['’](?=\p{L})/i
    CONTRACTION = /['’](?:ll|m|ve|d|re|t)\z/i
    POSSESSIVE = /['’]s?\z/
    SENTENCE_GOES_ON = [ ",", "(", ")", "'", "’", "_", "*" ].freeze

    RECENT_WORDS = 2_500
    # A name read twice counts in a short text, not in a long one.
    LONG_TEXT = 60_000

    # What a selection names, without what surrounds it: "Elizabeth’s," is "Elizabeth".
    def self.clean(text)
      text.to_s.squish.gsub(/\A[^\p{L}\p{N}]+|[^\p{L}\p{N}]+\z/, "").sub(POSSESSIVE, "").sub(/\A(?:[ld]|qu)['’](?=\p{Lu})/i, "")
    end

    # The Name written this way ("Mr Darcy" and "Mr. Darcy" are the same), or nil.
    def self.find(names, text)
      wanted = clean(text).delete(".")
      names.find { |name| name.spellings.any? { _1.delete(".") == wanted } }
    end

    # except: full names that belong to no one in the book, such as its author's in a preface.
    def initialize(texts, language: nil, except: [])
      @texts = texts
      @except = except.map(&:split)
      @language = language.to_s[0, 2].downcase
    end

    # Every Name of the text, the most mentioned first.
    def call
      names = group(person_forms(runs.reject { @except.include?(_1.words) })).map { |forms, shared| name(forms, shared) }
      list(names).sort_by { |name| [ -name.mentions, name.label ] }
    end

    private

    Run = Struct.new(:title, :raw_title, :words, :previous, :following, :starts_sentence, :at)
    Form = Struct.new(:title, :words, :count, :spoke, :articles, :places, :spellings, :last)

    # A family name most often written alone stands for all who bear it; the others are listed one by one. The
    # mentions of a shared name are those of everyone.
    def list(names)
      least = @texts.sum(&:length) > LONG_TEXT ? 3 : 2
      counts = names.reject { _1.shared.any? }.to_h { [ _1.label, _1.mentions ] }
      leading = names.select { |name| name.shared.any? && name.shared.all? { name.mentions > counts[_1].to_i } }
      covered = leading.flat_map(&:shared)
      names.map do |name|
        listed = name.mentions >= least && (name.shared.any? ? leading.include?(name) : covered.exclude?(name.label))
        name.with(listed:, mentions: name.mentions + name.shared.sum { counts[_1].to_i })
      end
    end

    # --- Reading the text: runs of capitalized words, with what surrounds them ---

    def runs
      @lowercase = Hash.new(0)
      @inside = Hash.new(0) # capitalized although no sentence starts there
      @tokens = 0
      found = []
      @texts.each { |text| read(text) { found << _1 } }
      found
    end

    def read(text)
      run = nil
      previous = nil
      start = true
      close = lambda do |following|
        yield run.tap { _1.following = following } if run&.words&.any?
        run = nil
      end

      text.scan(TOKEN) do |token|
        @tokens += 1
        unless token.match?(LETTER)
          if run && run.words.empty? && (token == "\n" || (token == "." && ABBREVIATED.include?(run.raw_title.downcase)))
            run.raw_title += "." if token == "."
            next
          end
          close.(nil)
          start = true unless token == "\n" || token.in?(SENTENCE_GOES_ON)
          previous = nil unless token == "\n"
          next
        end

        if (elision = token[ELISION])
          token = token.delete_prefix(elision)
          close.(nil)
          previous = elision.downcase.start_with?("l") ? "la" : nil
          start = false
        end
        if token.match?(CONTRACTION) || !token.match?(CAPITAL)
          word = token.downcase
          if run && PARTICLES.include?(word)
            run.words << word if run.words.any?
          elsif title?(word, token)
            close.(word)
            run = Run.new(TITLES[word], token, [], previous, nil, false, @tokens)
          else
            @lowercase[word] += 1
            close.(word)
          end
          previous = word
        else
          token = token.sub(POSSESSIVE, "")
          word = token.downcase
          if title?(word, token)
            close.(word)
            run = Run.new(TITLES[word], token, [], previous, nil, start, @tokens)
          elsif token == token.upcase # a heading, an initial, "I"
            close.(word)
          else
            run ||= Run.new(nil, nil, [], previous, nil, start, @tokens)
            run.words << token
          end
          previous = word
        end
        start = false
      end
      close.(nil)
    end

    def title?(word, token)
      return false unless TITLES.key?(word)

      token.match?(CAPITAL) ? word.length > 1 || token == "M" : word.length > 2 && KIN.exclude?(word)
    end

    # --- Keeping people ---

    def person_forms(runs)
      runs.each do |run|
        run.words.each_with_index { |word, index| @inside[word] += 1 if index.positive? || run.title || !run.starts_sentence }
      end
      forms = {}
      runs.each do |run|
        words = run.words
        first = words.index { name_word?(_1) } or next
        words = words[first..words.rindex { name_word?(_1) }]
        # "When Elizabeth": what comes before "When" says nothing about her.
        cut = first.positive?
        if !run.title && !cut && words.size > 1 && PLACES.include?(run.previous) # "In Petersburg Pierre"
          words = words.drop(1)
          cut = true
        end
        next unless name_word?(words.first)

        form = forms[[ run.title, words ]] ||= Form.new(run.title, words, 0, 0, 0, 0, Hash.new(0), 0)
        form.count += 1
        form.last = run.at
        form.spellings[[ run.raw_title, *words ].compact.join(" ")] += 1
        form.spoke += 1 if SPEECH.include?(run.following) || (!cut && SPEECH.include?(run.previous))
        form.articles += 1 if !cut && article?(run.previous)
        form.places += 1 if !cut && PLACES.include?(run.previous)
      end
      without_chance_pairs(forms.values).select { person?(_1) }
    end

    # Two names side by side once in a while ("to Natásha Pierre said") are not a full name.
    def without_chance_pairs(forms)
      counts = Hash.new(0)
      forms.each { |form| form.words.each { counts[_1] += form.count } }
      pairs = forms.group_by(&:words).select do |words, same|
        count = same.sum(&:count)
        words.one? || ((count > 1 || same.any?(&:title)) && count >= 0.01 * words.map { counts[_1] }.min)
      end
      pairs.values.flatten
    end

    def name_word?(word)
      return false if PARTICLES.include?(word) || word.length < 2

      inside = @inside[word]
      lowercase = @lowercase[word.downcase]
      inside.positive? && (lowercase <= inside / 2 || (inside >= 12 && lowercase < inside * 4)) # "Rose", "Will"
    end

    def article?(word) = ARTICLES.include?(word) && !(word == "a" && @language.in?(PERSONAL_A))

    def person?(form)
      return true if form.title
      return false if NOT_PEOPLE.include?(form.words.first.downcase)

      spoke, articles, places = [ form.spoke, form.articles, form.places ].map { _1.fdiv(form.count) }
      # Every German noun has a capital: only people speak.
      return form.spoke.positive? && articles < 0.2 if @language == "de"

      !(articles + places >= 0.3 && spoke < 0.1) && !(places >= 0.1 && spoke < 0.02)
    end

    # --- Telling who is who ---

    # [ [ forms of one person, labels of the people who share the name ] ]
    def group(forms)
      long, short = forms.partition { full?(_1) }
      people = long.group_by { |form| [ (form.title if form.title.in?(MARRIED)), form.words ] }
      people = join_longer(people).values
      shared = []

      short.group_by { |form| form.words.first }.each do |word, same|
        titled, alone = same.partition(&:title)
        titled = titled.group_by(&:title).values
        named = people.select { |person| person.any? { full?(_1) && _1.words.include?(word) } }
        given = named.reject { |person| person.all? { _1.title.in?(MARRIED) } }

        if given.size == 1 && given.first.any? { full?(_1) && _1.words.first == word } # a first name: hers alone
          given.first.concat(titled.flatten, alone)
          next
        end

        titled = titled.reject do |same_title| # "Mr. Bingley" is the "Mr. Charles Bingley" met once
          owners = named.select { |person| person.any? { full?(_1) && _1.title == same_title.first.title } }
          owners.first.concat(same_title) if owners.one?
        end
        people.concat(titled)
        named += titled
        if named.size > 1 then shared << [ alone, named ] if alone.any?
        elsif named.one? then named.first.concat(alone)
        elsif alone.any? then people << alone
        end
      end

      people.map { [ _1, [] ] } + shared.map { |alone, named| [ alone, named.map { |person| label(person) } ] }
    end

    def full?(form) = form.words.count { !PARTICLES.include?(_1) } > 1

    # "Dulcinea del Toboso" and "Lady Catherine de Bourgh" under their longest form, when there is only one.
    def join_longer(people)
      people.keys.sort_by { _1.last.size }.each do |key|
        title, words = key
        longer = people.keys.select { |other_title, other| other_title == title && other.size > words.size && other.first(words.size) == words }
        people[longer.first].concat(people.delete(key)) if longer.one?
      end
      people
    end

    def name(forms, shared)
      label = label(forms)
      full = forms.select { full?(_1) }.max_by { |form| [ form.words.size, form.count ] }
      full = full.title.in?(MARRIED) ? label([ full ]) : full.words.join(" ") if full
      Name.new(label:, full: (full unless full == label), spellings: forms.flat_map { _1.spellings.keys }.uniq, mentions: forms.sum(&:count),
               recent: forms.map(&:last).max > @tokens - RECENT_WORDS, shared: shared.uniq, listed: false)
    end

    def label(forms)
      forms.flat_map { _1.spellings.to_a }.max_by { |spelling, count| [ count, spelling.length ] }.first.upcase_first
    end
  end
end
