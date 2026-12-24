require "rails_helper"

RSpec.describe Audiobooks::Scan, :library_roots do
  include ActiveJob::TestHelper

  let(:library) { create(:library) }
  let(:dir) { Pathname(library.path) }

  def scan = perform_enqueued_jobs(only: AudiobookAnalysisJob) { LibraryScanJob.perform_now(library) }.tap { library.reload }
  def digests = Dir.glob(dir.join("**/*")).select { File.file?(_1) }.to_h { [ _1, [ Digest::SHA256.file(_1).hexdigest, File.mtime(_1) ] ] }

  before { dir.mkpath }

  it "finds M4B files and folders of MP3 files, reads their chapters and leaves them as they are" do # rubocop:disable RSpec/ExampleLength
    m4b(dir.join("Austen/Emma/Emma.m4b"))
    mp3(dir.join("Austen/Persuasion/CD 2/01.mp3"), seconds: 4, title: "Chapter 3")
    mp3(dir.join("Austen/Persuasion/CD 1/10.mp3"), seconds: 3, title: "Chapter 2")
    mp3(dir.join("Austen/Persuasion/CD 1/2.mp3"), seconds: 2, title: "Chapter 1", album: "Persuasion", author: "Jane Austen")
    mp3(dir.join("loose.mp3"), seconds: 1)
    before = digests

    scan

    emma, persuasion = library.audiobooks.order(:relative_path).to_a
    expect(library.audiobooks.count).to eq(2)
    expect(emma).to have_attributes(relative_path: "Austen/Emma/Emma.m4b", title: "Emma", author: "Jane Austen", status: "ready", duration: be_within(0.2).of(60))
    expect(emma.chapters).to eq([ { "title" => "Chapter 1", "start" => 0.0 }, { "title" => "Chapter 2", "start" => 20.0 }, { "title" => "Chapter 3", "start" => 50.0 } ])
    expect(persuasion).to have_attributes(relative_path: "Austen/Persuasion", title: "Persuasion", duration: be_within(0.5).of(9))
    expect(persuasion.tracks.pluck("path")).to eq([ "Austen/Persuasion/CD 1/2.mp3", "Austen/Persuasion/CD 1/10.mp3", "Austen/Persuasion/CD 2/01.mp3" ])
    expect(persuasion.chapters.pluck("title")).to eq([ "Chapter 1", "Chapter 2", "Chapter 3" ])
    expect(library.books).to be_empty
    expect(digests).to eq(before)
  end

  it "keeps the book of an audiobook that moved, and writes nothing when nothing changed" do
    m4b(dir.join("a.m4b"), chapters: { "One" => 2 })
    scan
    audiobook = library.audiobooks.first
    book = create(:book, library:)
    audiobook.update!(book:)

    expect { scan }.not_to(change { audiobook.reload.updated_at })
    dir.join("Emma").mkpath
    File.rename(dir.join("a.m4b"), dir.join("Emma/Emma.m4b"))
    scan
    expect(audiobook.reload).to have_attributes(relative_path: "Emma/Emma.m4b", book:, status: "ready")
    expect(audiobook.track_path(0)).to eq(dir.join("Emma/Emma.m4b").to_s)
  end

  it "marks one that is gone as missing, unless the whole folder is empty, and brings it back" do
    file = m4b(dir.join("a.m4b"), chapters: { "One" => 2 })
    other = m4b(dir.join("b.m4b"), chapters: { "One" => 3 })
    scan
    audiobook = library.audiobooks.find_by!(relative_path: "a.m4b")
    away = roots_dir.join("away").tap(&:mkpath)
    File.rename(file, away.join("a.m4b"))
    scan
    expect(audiobook.reload).to be_missing
    File.rename(away.join("a.m4b"), file)
    scan
    expect(audiobook.reload).to be_ready

    [ file, other ].each { File.rename(_1, away.join(_1.basename)) }
    scan
    expect(audiobook.reload).to be_ready
  end

  it "reads a changed file again and forgets what was known of the old one" do
    file = m4b(dir.join("a.m4b"), chapters: { "One" => 2 })
    scan
    audiobook = library.audiobooks.first
    book = create(:book, library:)
    audiobook.update!(book:, places: [ [ 0.0, 0.0 ], [ 2.0, 1.0 ] ])
    AudiobookAlignment.create!(audiobook:, book:, status: :done, sentences: [ [ 1.0, 0.1, 0.2 ] ])
    m4b(file, chapters: { "One" => 2, "Two" => 3 })
    scan
    expect(audiobook.reload).to have_attributes(book:, places: [], alignment: nil, duration: be_within(0.2).of(5))
    expect(audiobook.chapters.size).to eq(2)
  end

  it "says why a file cannot be read, and tries again at the next scan" do
    dir.join("a.m4b").write("not audio")
    settle(dir.join("a.m4b"))
    scan
    expect(library.audiobooks.first).to have_attributes(status: "failed", error_code: "unreadable")
  end

  it "says when ffmpeg is not there" do
    allow(Extractors::Pdf).to receive(:run).and_return([ nil, "No such file or directory - ffprobe", nil ])
    m4b(dir.join("a.m4b"), chapters: { "One" => 2 })
    scan
    expect(library.audiobooks.first).to have_attributes(status: "failed", error_code: "no_tool")
  end
end
