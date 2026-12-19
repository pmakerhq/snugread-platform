module Sr
  # The cover frame of a book: stitched spine, fixed 2:3 ratio (no layout shift), the extracted cover
  # as a lazy responsive image, or the generated cover on cover-N when the book has none.
  # Overlays (format chip, badges) go in the block.
  class CoverComponent < ApplicationComponent
    CARD_SIZES = "(min-width: 1024px) 190px, (min-width: 640px) 25vw, 45vw".freeze

    def initialize(book:, alt: "", variants: %i[ thumb medium ], sizes: CARD_SIZES, lazy: true)
      @book = book
      @alt = alt
      @variants = variants
      @sizes = sizes
      @lazy = lazy
    end

    def call
      tag.span(safe_join([ image || generated, content ]), class: "sr-book__cover", style: "background:var(--cover-#{@book.id.to_i % 6 + 1})")
    end

    private
      def image
        return unless @book.cover.attached?

        urls = @variants.map { |name| [ name, helpers.url_for(@book.cover.variant(name)) ] }
        widths = { thumb: 200, medium: 400, large: 640 }
        tag.img(src: urls.first.last, srcset: urls.map { |name, url| "#{url} #{widths.fetch(name)}w" }.join(", "), sizes: @sizes,
                alt: @alt, width: 2, height: 3, loading: (:lazy if @lazy), decoding: :async)
      end

      def generated
        tag.span(@book.title.presence || File.basename(@book.relative_path, ".*"), class: "sr-book__generated", "aria-hidden": true)
      end
  end
end
