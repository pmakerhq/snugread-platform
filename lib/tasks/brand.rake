# Regenerates every raster brand asset from the SVG sources in design/brand/.
# Needs rsvg-convert (librsvg) and magick (ImageMagick, favicon.ico only).
require "tmpdir"

namespace :design do
  desc "Generate favicon, PWA, touch, social and mail rasters from design/brand/*.svg"
  task :icons do
    brand = Rails.root.join("design/brand")
    pub = Rails.root.join("public")
    render = lambda do |src, out, width, height = width|
      system("rsvg-convert", "-w", width.to_s, "-h", height.to_s, "-o", out.to_s, brand.join("#{src}.svg").to_s) || abort("rsvg-convert failed for #{src}")
    end

    render.("app-icon", pub.join("icon.png"), 512)
    render.("app-icon", pub.join("icon-192.png"), 192)
    render.("app-icon", pub.join("apple-touch-icon.png"), 180)
    render.("maskable", pub.join("icon-maskable-512.png"), 512)
    render.("app-icon", brand.join("app-icon-1024.png"), 1024)
    render.("social", pub.join("social.png"), 1200, 630)
    render.("social", Rails.root.join("site/social.png"), 1200, 630)
    render.("lockup", pub.join("logo-mail.png"), 640, 192) # 2x of the 320x96 header slot

    Dir.mktmpdir do |dir|
      ico = [ 16, 32, 48 ].map { |px| Pathname(dir).join("favicon-#{px}.png").tap { |f| render.("favicon", f, px) } }
      system("magick", *ico.map(&:to_s), pub.join("favicon.ico").to_s) || abort("magick failed")
    end
    FileUtils.cp(brand.join("favicon.svg"), pub.join("icon.svg"))
    FileUtils.cp(brand.join("favicon.svg"), Rails.root.join("site/icon.svg"))
    FileUtils.cp(pub.join("favicon.ico"), Rails.root.join("site/favicon.ico"))
    FileUtils.cp([ brand.join("lockup.svg"), brand.join("lockup-dark.svg") ], Rails.root.join("site"))
    # The static site uses the app's self-hosted fonts (SIL OFL 1.1, see app/assets/fonts/README.md).
    fonts = %w[ young-serif-400 atkinson-hyperlegible-next-400 atkinson-hyperlegible-next-600 atkinson-hyperlegible-mono-400 ]
    FileUtils.mkdir_p(Rails.root.join("site/fonts"))
    FileUtils.cp(fonts.map { |font| Rails.root.join("app/assets/fonts/#{font}.woff2") }, Rails.root.join("site/fonts"))
    puts "Brand rasters written to public/ and site/"
  end
end
