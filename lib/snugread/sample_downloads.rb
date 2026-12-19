require "net/http"
require "fileutils"

module Snugread
  # Curated public-domain books for the dev library only (never committed, never used by specs).
  # Sources and licenses were checked by hand on 2026-12-19:
  # - Standard Ebooks: CC0 editions of US public-domain texts (robots.txt allows these paths for
  #   generic clients; the download endpoint answers with a short redirect page carrying a token).
  # - Project Gutenberg: public domain in the US, "images" EPUB builds from the cache path.
  # - Internet Archive: pre-1929 scans (public domain in the US).
  # - Comics: no direct, login-free CBR/CBZ source with a clear public-domain status exists except
  #   Winsor McCay's Little Nemo (CC0 item on archive.org, 295 MB, hence opt-in with LARGE=1).
  module SampleDownloads
    USER_AGENT = "SnugReadSampleFetcher/1.0 (dev tool, sequential, https://snugread.com)".freeze
    PAUSE = 3 # seconds between requests

    Item = Struct.new(:url, :path, :large, keyword_init: true)

    def self.se(slug, path) = Item.new(url: "https://standardebooks.org/ebooks/#{slug}/downloads/#{slug.tr('/', '_')}.epub", path:)

    def self.gutenberg(id, path) = Item.new(url: "https://www.gutenberg.org/cache/epub/#{id}/pg#{id}-images.epub", path:)

    def self.archive(id, file, path, large: false) = Item.new(url: "https://archive.org/download/#{id}/#{file}", path:, large:)

    ITEMS = [
      se("jane-austen/pride-and-prejudice", "Standard Ebooks/Jane Austen/Pride and Prejudice.epub"),
      se("jane-austen/emma", "Standard Ebooks/Jane Austen/Emma.epub"),
      se("arthur-conan-doyle/the-adventures-of-sherlock-holmes", "Standard Ebooks/Arthur Conan Doyle/The Adventures of Sherlock Holmes.epub"),
      se("arthur-conan-doyle/the-hound-of-the-baskervilles", "Standard Ebooks/Arthur Conan Doyle/The Hound of the Baskervilles.epub"),
      se("mary-shelley/frankenstein", "Standard Ebooks/Mary Shelley/Frankenstein.epub"),
      se("h-g-wells/the-time-machine", "Standard Ebooks/H. G. Wells/The Time Machine.epub"),
      se("l-frank-baum/the-wonderful-wizard-of-oz", "Standard Ebooks/L. Frank Baum/Oz/Oz 01 - The Wonderful Wizard of Oz.epub"),
      se("l-frank-baum/the-marvelous-land-of-oz", "Standard Ebooks/L. Frank Baum/Oz/Oz 02 - The Marvelous Land of Oz.epub"),
      se("l-frank-baum/ozma-of-oz", "Standard Ebooks/L. Frank Baum/Oz/Oz 03 - Ozma of Oz.epub"),
      se("edgar-rice-burroughs/a-princess-of-mars", "Standard Ebooks/Edgar Rice Burroughs/Barsoom/Barsoom 01 - A Princess of Mars.epub"),
      se("edgar-rice-burroughs/the-gods-of-mars", "Standard Ebooks/Edgar Rice Burroughs/Barsoom/Barsoom 02 - The Gods of Mars.epub"),
      se("edgar-rice-burroughs/the-warlord-of-mars", "Standard Ebooks/Edgar Rice Burroughs/Barsoom/Barsoom 03 - The Warlord of Mars.epub"),
      gutenberg(11, "Project Gutenberg/Lewis Carroll/Alice's Adventures in Wonderland.epub"),
      gutenberg(1661, "Project Gutenberg/Arthur Conan Doyle/The Adventures of Sherlock Holmes (PG).epub"),
      gutenberg(2701, "Project Gutenberg/Herman Melville/Moby Dick.epub"),
      archive("bwb_S0-BUX-060", "bwb_S0-BUX-060.pdf", "Internet Archive/Edwin A. Abbott/Flatland (1884).pdf"),
      archive("relativitythespe00einsuoft", "relativitythespe00einsuoft.pdf", "Internet Archive/Albert Einstein/Relativity (1920).pdf"),
      archive("danceman036", "danceman036.pdf", "Internet Archive/Anonymous/A Treatise on the Art of Dancing (1810).pdf"),
      archive("danceman144", "danceman144.pdf", "Internet Archive/Anonymous/The Amateur's Vade Mecum on Dancing (1870).pdf"),
      archive("LittleNemo1905-14FromWinsorMccayAsCbz", "little-nemo-all-421.cbz", "Internet Archive/Winsor McCay/Little Nemo (1905-14).cbz", large: true)
    ].freeze

    module_function

    # Downloads every missing item into dir, one at a time. Returns the downloaded paths.
    def download(dir, include_large: false, io: $stdout)
      ITEMS.reject { |item| item.large && !include_large }.filter_map do |item|
        target = File.join(dir, item.path)
        next io.puts("skip #{item.path} (exists)") if File.exist?(target)

        FileUtils.mkdir_p(File.dirname(target))
        fetch(item.url, target)
        io.puts("ok   #{item.path}")
        sleep PAUSE
        target
      rescue StandardError => e
        io.puts("FAIL #{item.path}: #{e.message}")
        nil
      end
    end

    def fetch(url, target, limit = 6)
      raise "too many redirects" if limit.zero?

      uri = URI(url)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 120) do |http|
        http.request_get(uri, "User-Agent" => USER_AGENT) do |response|
          case response
          when Net::HTTPRedirection then return fetch(URI.join(url, response["location"]).to_s, target, limit - 1)
          when Net::HTTPSuccess
            return stream(response, target) unless response["content-type"].to_s.include?("xhtml")

            # Standard Ebooks: "download started" page whose meta refresh carries the real, tokenized URL.
            refresh = response.body[/url=(\/[^"]+)/, 1] or raise "unexpected HTML response"
            return fetch(URI.join(url, refresh.gsub("&amp;", "&")).to_s, target, limit - 1)
          else raise "HTTP #{response.code}"
          end
        end
      end
    end

    def stream(response, target)
      partial = "#{target}.part"
      File.open(partial, "wb") { |file| response.read_body { |chunk| file.write(chunk) } }
      File.rename(partial, target)
    end
  end
end
