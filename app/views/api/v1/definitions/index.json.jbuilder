json.word @lookup.word
json.definitions(@lookup.definitions) { |definition| json.(definition, :headword, :html, :source, :url) }
json.wiktionary_unavailable @lookup.unavailable?
