# The incremental sync contract shared by the lists of a user's records. The including group defines `token_user`,
# `headers`, `list_path`, `create_record` (called with a user, makes a record, on a new book when `of_a_book`) and `key` (the
# JSON identifier).
RSpec.shared_examples "an incremental sync list" do |of_a_book: true|
  def sync(params = {})
    get list_path, params: params, headers: headers
    expect(response).to have_http_status(:ok)
    response.parsed_body
  end

  def key_of(record) = record[key]

  it "lists only the user's records changed after updated_since, in updated_at then id order", :aggregate_failures do
    newest, old, recent = Array.new(3) { create_record.call(token_user) }
    newest.update_columns(updated_at: 1.hour.ago)
    old.update_columns(updated_at: 3.hours.ago)
    recent.update_columns(updated_at: 2.hours.ago)
    create_record.call(create(:user))

    expect(sync["data"].pluck(key)).to eq([ old, recent, newest ].map { key_of(_1) })
    expect(sync(updated_since: 150.minutes.ago.iso8601(3))["data"].pluck(key)).to eq([ recent, newest ].map { key_of(_1) })
  end

  it "lists deletions with the updates, for their owner and only since a date", :aggregate_failures do
    deleted = create_record.call(token_user)
    foreign = create_record.call(create(:user))
    since = 1.minute.ago.iso8601(3)
    [ deleted, foreign ].each(&:destroy!)
    kept = create_record.call(token_user)

    data = sync(updated_since: since)["data"]
    expect(data.pluck(key)).to eq([ key_of(deleted), key_of(kept) ])
    expect(data.first).to match(key => key_of(deleted), "deleted" => true, "updated_at" => a_string_matching(/\A\d{4}-\d\d-\d\dT/))
    expect(data.last).not_to have_key("deleted")
    expect(sync["data"].pluck(key)).to eq([ key_of(kept) ])
    expect(sync(updated_since: Time.current.iso8601(6))["data"]).to be_empty
  end

  it "lists a record written before a sync but committed after it, then the same record again", :aggregate_failures do
    since = sync.dig("meta", "server_time")
    record = create_record.call(token_user)
    record.update_columns(updated_at: 5.seconds.ago)

    first = sync(updated_since: since)
    expect(first["data"].pluck(key)).to eq([ key_of(record) ])
    expect(sync(updated_since: first.dig("meta", "server_time"))["data"]).to eq(first["data"])
  end

  it "pages through updates and deletions without a gap or a repeat" do
    records = Array.new(5) { create_record.call(token_user) }
    records.values_at(0, 3).each(&:destroy!)
    since = 1.minute.ago.iso8601(3)

    pages = [ sync(updated_since: since, per_page: 2) ]
    pages << sync(updated_since: since, per_page: 2, cursor: pages.last.dig("meta", "next_cursor")) while pages.last.dig("meta", "next_cursor")

    expect(pages.flat_map { _1["data"].pluck(key) }).to eq(records.values_at(1, 2, 4, 0, 3).map { key_of(_1) })
    expect(pages.size).to eq(3)
  end

  it "records the deletions of a deleted book", if: of_a_book do
    record = create_record.call(token_user)
    record.book.destroy!

    expect(sync(updated_since: 1.minute.ago.iso8601)["data"]).to contain_exactly(include(key => key_of(record), "deleted" => true))
  end
end
