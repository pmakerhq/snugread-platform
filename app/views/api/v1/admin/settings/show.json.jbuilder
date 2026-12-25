# Which backend is configured, never its key or its address.
json.(@setting, :ai_identification, :write_corrections, :reading_assistant, :reading_assistant_cloud, :wiktionary_lookup, :transcription)
json.reading_assistant_available ReadingAssistant.available?
json.transcription_available Audiobooks::Transcriber.available?
json.ai_backend LanguageModel.backend&.name&.demodulize&.underscore
json.identification_sources Identification.sources
json.automatic_identification Enrichment.auto?
json.public_url Snugread::PublicUrl.current&.to_s
json.external_library_roots Library.external_roots.map(&:to_s)
json.dictionaries(Dictionaries.all) { |dictionary| json.(dictionary, :name, :language, :words, :state, :error) }
if Setting.search_by_meaning?
  done, total = BookMeaning.progress
  json.search_by_meaning({ model: Embeddings.model, done:, total:, problem: MeaningIndexJob.problem })
else
  json.search_by_meaning nil
end
