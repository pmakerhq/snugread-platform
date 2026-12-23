require "rails_helper"

# Generated clients name their methods after operationId and their types after the named schemas.
RSpec.describe "OpenAPI document" do # rubocop:disable RSpec/DescribeClass
  let(:operations) do
    document = YAML.load_file(Rails.root.join("swagger/v1/swagger.yaml"))
    document["paths"].values.flat_map { |path| path.slice("get", "post", "put", "patch", "delete").values }
  end

  it "gives every operation a unique operationId" do
    ids = operations.pluck("operationId")
    expect(ids).to all(be_present)
    expect(ids).to eq(ids.uniq)
  end

  it "uses named schemas for every JSON body" do
    bodies = operations.flat_map { |operation| [ operation["requestBody"], *operation["responses"].values ] }
    schemas = bodies.compact.filter_map { |body| body.dig("content", "application/json", "schema") }
    expect(schemas).to be_present.and all(include("$ref"))
  end
end
