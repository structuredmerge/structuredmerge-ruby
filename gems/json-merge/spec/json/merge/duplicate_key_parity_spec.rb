# frozen_string_literal: true

require "spec_helper"

RSpec.describe "JSON duplicate member parity boundary" do
  let(:fixture_path) do
    File.expand_path("../../../../../../fixtures/polyglot/typed-core/json_duplicate_object_keys.json", __dir__)
  end
  let(:fixture) { JSON.parse(File.read(fixture_path)) }
  let(:input) { fixture.fetch("input") }
  let(:rust) { Json::Merge::RustHostProvider.new }

  before do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    skip "compiled Rust host unavailable" unless Json::Merge::RustHostProvider.available?
  end

  it "reports ambiguity in analysis and retains directional duplicate members" do
    expected = fixture.fetch("expected")
    base = input.fetch("base")
    ours = input.fetch("ours")

    rust_analysis = rust.analyze(source: base, dialect: :json)
    rust_diff = rust.diff2(before_source: base, after_source: ours, dialect: :json)
    expect(rust_analysis).to include(ok: false)
    expect(rust_diff).to include(ok: false)
    expect(rust_analysis.dig(:diagnostics, 0, :category).to_s).to eq(
      expected.dig("rust_tslp", "analyze", "diagnostic_category")
    )
    expect(rust_diff.dig(:diagnostics, 0, :category).to_s).to eq(
      expected.dig("rust_tslp", "diff2", "diagnostic_category")
    )

    merged = Json::Merge.merge_json(ours, base, :json)
    expect(merged).to include(ok: true, output: base)
  end

  it "preserves exact and one-sided revisions, and reports competing duplicate-key edits as a conflict" do
    expected = fixture.fetch("expected")
    input = fixture.fetch("input")

    {
      merge3_exact: [input.fetch("base"), input.fetch("base"), input.fetch("base")],
      merge3_one_sided: [input.fetch("base"), input.fetch("ours"), input.fetch("base")]
    }.each do |case_name, (base, ours, theirs)|
      rust_result = rust.merge3(base_source: base, ours_source: ours, theirs_source: theirs, dialect: :json)
      expected_output = expected.dig("rust_tslp", case_name.to_s, "output")
      expect(rust_result).to include(ok: true, output: expected_output)
    end

    conflict_input = [
      input.fetch("base"),
      input.fetch("ours"),
      input.fetch("theirs")
    ]
    rust_conflict = rust.merge3(
      base_source: conflict_input[0], ours_source: conflict_input[1],
      theirs_source: conflict_input[2], dialect: :json
    )
    expect(rust_conflict).to include(ok: false, output: nil)
    conflict = rust_conflict.fetch(:conflicts).first.dig(:typed_record, :canonical)
    expect(conflict).to include(code: "merge.edit_edit", category: :content)
    expect(conflict.fetch(:subject)).to include(structural_path: "/", whole_document: true)
  end
end
