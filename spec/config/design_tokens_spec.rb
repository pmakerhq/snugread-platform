require "rails_helper"

RSpec.describe "Design tokens", type: :task do
  def luminance(hex)
    red, green, blue = hex.delete("#").scan(/../).map do |channel|
      value = channel.hex / 255.0
      value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
    end
    (0.2126 * red) + (0.7152 * green) + (0.0722 * blue)
  end

  def contrast(one, other)
    low, high = [ luminance(one), luminance(other) ].sort
    (high + 0.05) / (low + 0.05)
  end

  it "keeps the title readable (WCAG AA, 4.5:1) on every generated cover, in every theme" do
    colors = JSON.parse(Rails.root.join("design/tokens.json").read).dig("color", "tokens").to_h { [ _1["name"], _1["value"] ] }
    covers = colors.select { |name, _| name.match?(/\Acover-\d+\z/) }

    ratios = covers.flat_map { |name, themes| themes.map { |theme, hex| [ "#{name} #{theme}", contrast(hex, colors["cover-ink"][theme]) ] } }.to_h
    expect(ratios.size).to eq(18)
    expect(ratios.select { |_, ratio| ratio < 4.5 }).to be_empty
  end
end
