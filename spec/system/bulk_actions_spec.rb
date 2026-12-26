require "rails_helper"

RSpec.describe "Bulk actions", :library_roots, type: :system do
  include ActiveJob::TestHelper

  let(:library) { create(:library, name: "Novels") }
  let(:titles) { %w[ Alpha Bravo Charlie Delta ] }

  before do
    titles.each { |title| create(:book, library: library, title: title, sort_title: title, status: "ready") }
  end

  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "lets an admin select three books, set their language and read the summary" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    sign_in(create(:user, :admin))
    visit library_path(library.slug)

    expect(page).to have_no_css(".sr-bulkbar")
    check "Select Alpha"
    check "Select Bravo"
    check "Select Charlie"
    expect(page).to have_css("[role=status]", text: "3 books selected")
    within(".sr-bulkbar") { click_button "Language" }

    within("dialog[open]") do
      expect(page).to have_css("h2", text: "Set the language")
      select "French", from: "Language"
      click_button "Set language"
    end
    expect(page).to have_content("Working on 3 books.")
    expect(page).to have_no_css(".sr-bulkbar")
    expect(page).to have_no_checked_field

    perform_enqueued_jobs
    click_link "See the summary"

    expect(page).to have_css("h1", text: "Set language")
    expect(page).to have_content("Completed")
    expect(page).to have_content("3 done, 0 failed")
    expect(Book.where(language: "fr").pluck(:title)).to contain_exactly("Alpha", "Bravo", "Charlie")
  end

  it "moves books to another library" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    Book.find_each { |book| File.write(File.join(library.path, book.relative_path).tap { FileUtils.mkdir_p(File.dirname(it)) }, book.title) }
    comics = create(:library, name: "Comics")
    sign_in(create(:user, :admin))
    visit library_path(library.slug)

    check "Select Alpha"
    check "Select Bravo"
    within(".sr-bulkbar") { click_button "Move" }
    within("dialog[open]") do
      expect(page).to have_css("h2", text: "Move to another library")
      select "Comics", from: "Library"
      click_button "Move books"
    end
    expect(page).to have_content("Working on 2 books.")

    perform_enqueued_jobs(only: BulkOperationJob)
    click_link "See the summary"
    expect(page).to have_content("2 done, 0 failed")
    expect(comics.books.pluck(:title)).to contain_exactly("Alpha", "Bravo")
  end

  it "offers to create a library when there is no other one" do
    sign_in(create(:user, :admin))
    visit library_path(library.slug)

    check "Select Alpha"
    within(".sr-bulkbar") { click_button "Move" }

    within("dialog[open]") { expect(page).to have_link("Create a library", href: new_admin_library_path) }
  end

  it "selects the whole page and clears the selection" do
    sign_in(create(:user, :admin))
    visit library_path(library.slug)

    check "Select all 4 books on this page"
    expect(page).to have_css("[role=status]", text: "4 books selected")
    click_button "Clear selection"

    expect(page).to have_no_css(".sr-bulkbar")
    expect(page).to have_no_checked_field
  end

  def selected_titles = page.all(".sr-book-select input:checked").map { |box| box["data-title"] }

  it "selects a range with Shift and a click on a checkbox or a cover" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    sign_in(create(:user, :admin))
    visit library_path(library.slug)

    check "Select Bravo"
    find_field("Select Delta").click(:shift)
    expect(page).to have_css("[role=status]", text: "3 books selected")
    expect(selected_titles).to eq(%w[ Bravo Charlie Delta ])

    click_button "Clear selection"
    check "Select Charlie"
    find(".sr-book__title", text: "Alpha").click(:shift)
    expect(page).to have_css("[role=status]", text: "3 books selected")
    expect(selected_titles).to eq(%w[ Alpha Bravo Charlie ])
    expect(page).to have_current_path(library_path(library.slug))

    find(".sr-book__title", text: "Alpha").click
    expect(page).to have_css("h1", text: "Alpha")
  end

  it "grows and shrinks the selection by one row with Shift and the arrows" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    sign_in(create(:user, :admin))
    page.current_window.resize_to(390, 844) # two covers per row
    visit library_path(library.slug)

    check "Select Alpha"
    find_field("Select Alpha").send_keys(%i[ shift down ])
    expect(page).to have_css("[role=status]", text: "4 books selected")
    page.send_keys(%i[ shift up ])
    expect(page).to have_css("[role=status]", text: "1 book selected")
    expect(selected_titles).to eq(%w[ Alpha ])
  end

  it "confirms removal with the count and what happens to the files, and closes with Escape" do # rubocop:disable RSpec/ExampleLength
    sign_in(create(:user, :admin))
    visit library_path(library.slug)
    check "Select Alpha"
    within(".sr-bulkbar") { click_button "Remove" }

    within("dialog[open]") do
      expect(page).to have_content("1 book will be moved to the trash")
      expect(page).to have_content("An admin can restore it from there")
      expect(page).to have_button("Remove 1 book")
    end
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
  end

  it "shows a member only the collection action and files the books" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    member = create(:user)
    collection = create(:collection, user: member, name: "To lend")
    sign_in(member)
    visit library_path(library.slug)

    check "Select Alpha"
    check "Select Delta"
    within(".sr-bulkbar") do
      expect(page).to have_button("Add to collection")
      expect(page).to have_no_button("Series")
      expect(page).to have_no_button("Remove")
      click_button "Add to collection"
    end
    within("dialog[open]") do
      select "To lend", from: "Collection"
      click_button "Add to collection"
    end
    expect(page).to have_content("Working on 2 books.")

    perform_enqueued_jobs
    expect(collection.reload.books.pluck(:title)).to contain_exactly("Alpha", "Delta")
  end

  it "fits the bar on a phone and opens the other actions from a More menu" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    sign_in(create(:user, :admin))
    page.current_window.resize_to(390, 844)
    visit library_path(library.slug)

    check "Select Alpha"
    bar = find(".sr-bulkbar")
    expect(page.evaluate_script("(() => { const bar = document.querySelector('.sr-bulkbar'); return bar.scrollWidth <= bar.clientWidth })()")).to be(true)
    within(bar) do
      expect(page).to have_no_button("Language")
      find("summary", text: "More").click
      expect(page).to have_button("Series")
      click_button "Language"
    end

    within("dialog[open]") { expect(page).to have_css("h2", text: "Set the language") }
    find("dialog[open]").send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
  end
end
