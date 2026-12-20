require "rails_helper"
require "i18n/tasks"

RSpec.describe I18n do
  let(:i18n) { I18n::Tasks::BaseTask.new }
  let(:missing_keys) { i18n.missing_keys }
  let(:unused_keys) { i18n.unused_keys }
  let(:inconsistent_interpolations) { i18n.inconsistent_interpolations }

  it "does not have missing keys" do
    expect(missing_keys).to be_empty, "Missing #{missing_keys.leaves.count} i18n keys, run `i18n-tasks missing' to show them"
  end

  it "does not have unused keys" do
    expect(unused_keys).to be_empty, "#{unused_keys.leaves.count} unused i18n keys, run `i18n-tasks unused' to show them"
  end

  it "is normalized" do
    expect(i18n.non_normalized_paths).to be_empty, "Run `i18n-tasks normalize' to fix"
  end

  # Failed books store "extractors.errors.<key>" and Book#error_reason translates it on display: a
  # key missing in one locale shows the generic reason there instead of the real one.
  it "translates every error key the extractors can store, in English and French" do
    sources = Rails.root.glob("app/**/*.rb").map(&:read).join("\n")
    keys = sources.scan(/(?:UnreadableFile|DrmProtected)\.new\(([^)]*)\)/).flatten.flat_map { _1.scan(/:([a-z_]+)/).flatten }
    keys += [ "drm_protected" ] + sources.scan(/warning: :([a-z_]+)/).flatten
    expect(keys).to include("pdf_malformed", "archive_unreadable", "missing_container")
    keys.uniq.each do |key|
      %i[ en fr ].each { |locale| expect(described_class.exists?("extractors.errors.#{key}", locale)).to be(true), "extractors.errors.#{key} is missing in #{locale}" }
    end
  end

  it "has consistent interpolations" do
    expect(inconsistent_interpolations).to be_empty, "Run `i18n-tasks check-consistent-interpolations' to show them"
  end
end
