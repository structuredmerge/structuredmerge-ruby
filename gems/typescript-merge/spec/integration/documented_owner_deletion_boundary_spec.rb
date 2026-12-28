# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe "TypeScript documented owner deletion" do
  let(:fixture) do
    fixture_id = "typescript_merge3_delete_documented_owner_with_independent_edit"
    JSON.parse(File.read(File.expand_path("../../../../../fixtures/polyglot/typed-core/#{fixture_id}.json", __dir__)))
  end
  let(:request) do
    input = fixture.fetch("input")
    {base_source: input.fetch("base"), ours_source: input.fetch("ours"), theirs_source: input.fetch("theirs")}
  end

  before { skip "compiled Rust host unavailable" unless TypeScript::Merge::RustHostProvider.available? }

  it "deletes the JSDoc with its owner beside an independent edit" do
    result = TypeScript::Merge::RustHostProvider.new.merge3(request)

    expect(result).to include(ok: true, output: fixture.dig("rust_host_expected", "output"), conflicts: [])
  end
end
