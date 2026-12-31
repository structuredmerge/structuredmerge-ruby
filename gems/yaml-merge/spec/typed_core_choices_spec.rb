# frozen_string_literal: true

require "spec_helper"

RSpec.describe Yaml::Merge::TypedCoreProvider do
  subject(:provider) { described_class.new }

  before do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
  end

  let(:sources) do
    {base_source: "a: 1\nb: 1\n", ours_source: "a: 2\n", theirs_source: "a: 3\nb: 2\nc: 1\n"}
  end

  it "reports what both sides changed as conflicts" do
    expect(provider.merge3(sources)).to include(ok: false)
  end

  it "lets ours stand where both sides changed" do
    result = provider.merge3(**sources, conflict_resolution: :ours)

    expect(result).to include(ok: true, output: "a: 2\nc: 1\n", conflicts: [])
  end

  it "refuses a conflict resolution the core does not know" do
    expect(provider.merge3(**sources, conflict_resolution: :theirs)).to include(ok: false, output: nil)
  end

  it "leaves the destination's list items alone" do
    result = provider.merge2(
      incoming_source: "list:\n  - a\n  - b\nnew: 1\n",
      current_source: "list:\n  - a\n",
      add_template_only_items: false
    )

    expect(result.fetch(:output)).to eq("list:\n  - a\nnew: 1\n")
  end
end
