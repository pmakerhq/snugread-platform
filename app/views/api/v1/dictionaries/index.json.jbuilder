json.dictionaries(@dictionaries) { |dictionary| json.(dictionary, :name, :language, :words) }
json.wiktionary Setting.wiktionary_lookup?
