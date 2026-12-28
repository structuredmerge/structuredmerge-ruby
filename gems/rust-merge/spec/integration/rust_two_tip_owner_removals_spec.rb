# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Rust two-tip owner-removal source emission" do
  before { skip "compiled typed core is unavailable" unless Rust::Merge::RustHostProvider.available? }

  it "keeps the retained owner with its comment and takes each removed owner with its gap" do
    fixture_path = File.expand_path(
      "../../../../../fixtures/polyglot/typed-core/rust_merge3_two_tip_owner_removals.json",
      __dir__
    )
    fixture = JSON.parse(File.read(fixture_path))
    input = fixture.fetch("input")
    request = {
      base_source: input.fetch("base"),
      ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs")
    }
    rust = Rust::Merge::RustHostProvider.new.merge3(request.merge(
      family: :rust,
      dialect: :rust,
      backend: :rust_tslp,
      profile_id: :source_preserving
    ))

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq("// middle\nfn middle() {}\n")
  end
end
