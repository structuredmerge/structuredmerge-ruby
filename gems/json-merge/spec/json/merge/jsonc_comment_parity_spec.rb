# frozen_string_literal: true

require "spec_helper"

RSpec.describe "JSONC comment preservation through the core walk" do
  it "keeps an existing member's trailing comment when another member is appended" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    skip "compiled Rust host unavailable" unless Json::Merge::RustHostProvider.available?

    fixture_ids = %w[jsonc_inline_comment_member_append jsonc_block_comment_member_append
      jsonc_compact_block_comment_member_append jsonc_block_comment_after_comma_member_append]
    fixture_paths = fixture_ids.map do |id|
      File.expand_path("../../../../../../fixtures/polyglot/typed-core/#{id}.json", __dir__)
    end

    fixture_paths.each do |fixture_path|
      fixture = JSON.parse(File.read(fixture_path))
      incoming = fixture.dig("input", "incoming")
      current = fixture.dig("input", "current")
      expected = fixture.dig("expected", "output")
      merged = Json::Merge.merge_json(incoming, current, :jsonc)
      expect(merged).to include(ok: true, output: expected), fixture_path
      kept = fixture_path.include?("block_comment") ? "/* keep inline */" : "// keep inline"
      expect(merged.fetch(:output)).to include(kept)
    end
  end
end
