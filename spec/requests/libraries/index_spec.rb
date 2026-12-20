require "rails_helper"

RSpec.describe "Libraries index", :library_roots, type: :request do
  let(:admin) { create(:user, :admin) }

  def add_library(name, books: 0, covers: 0)
    create(:library, name:).tap do |library|
      Array.new(books) { |i| create(:book, library:, status: "ready", title: "#{name} #{i}") }.first(covers).each { |book| attach_cover(book) }
    end
  end

  def queries_for(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    count
  end

  before { sign_in_as(admin) }

  it "renders a card per library with its counts and covers" do
    add_library("Novels", books: 3, covers: 1)
    add_library("Empty")

    get libraries_path

    expect(response.body).to include("3 books").and include("No books yet")
    expect(response.body.scan("sr-libcard__slot").size).to eq(2 + 5)
  end

  it "keeps the query count flat as libraries grow" do
    add_library("A", books: 2, covers: 1)
    add_library("B", books: 2, covers: 1)
    get libraries_path
    few = queries_for { get libraries_path }

    add_library("C", books: 3, covers: 2)
    add_library("D", books: 2, covers: 2)
    expect(queries_for { get libraries_path }).to eq(few)
  end
end
