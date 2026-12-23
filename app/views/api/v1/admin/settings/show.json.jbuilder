# Which backend is configured, never its key or its address.
json.(@setting, :ai_identification, :write_corrections)
json.ai_backend AiIdentification.backend&.name&.demodulize&.underscore
json.public_url Snugread::PublicUrl.current&.to_s
