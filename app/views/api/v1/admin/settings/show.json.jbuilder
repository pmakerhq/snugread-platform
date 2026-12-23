# Which backend is configured, never its key or its address.
json.(@setting, :ai_identification, :write_corrections, :reading_assistant, :reading_assistant_cloud)
json.reading_assistant_available ReadingAssistant.available?
json.ai_backend LanguageModel.backend&.name&.demodulize&.underscore
json.identification_sources Identification.sources
json.automatic_identification Enrichment.auto?
json.public_url Snugread::PublicUrl.current&.to_s
