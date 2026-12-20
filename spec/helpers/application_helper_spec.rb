require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#sr_path" do
    it "breaks after each slash and keeps the file name apart" do
      html = helper.sr_path("Herman Melville/Moby-Dick/moby_dick.epub")

      expect(html).to include('title="Herman Melville/Moby-Dick/moby_dick.epub"')
      expect(html).to include('<span class="sr-path__dir">Herman Melville/<wbr>Moby-Dick/<wbr></span>')
      expect(html).to include('<span class="sr-path__file">moby_dick.epub</span>')
    end

    it "keeps the leading slash of an absolute path" do
      expect(helper.sr_path("/books")).to include('<span class="sr-path__dir">/<wbr></span><span class="sr-path__file">books</span>')
    end

    it "renders a bare file name without a folder part" do
      expect(helper.sr_path("alpha.epub")).not_to include("sr-path__dir")
    end

    it "escapes the path" do
      expect(helper.sr_path("<b>/x.epub")).to include("&lt;b&gt;/")
    end
  end
end
