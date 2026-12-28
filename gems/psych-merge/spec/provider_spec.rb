# frozen_string_literal: true

require "spec_helper"
require "json"
require "ast/merge/rspec/shared_examples"

# rubocop:disable Metrics/BlockLength -- provider contract, conformance, and adversarial cases share one executable surface
RSpec.describe Psych::Merge::Provider do
  subject(:provider) { described_class.new }

  before do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
  end

  let(:base) { "# retained\nalpha: base\nbeta: base\n" }
  let(:ours) { "# retained\nalpha: ours\nbeta: base\nours_only: left\n" }
  let(:theirs) { "# retained\nalpha: base\nbeta: theirs\ntheirs_only: right\n" }

  it "advertises and auto-registers the Psych YAML backend provider" do
    expect(provider).to have_attributes(provider_id: "ruby.yaml.psych", family: "yaml")
    expect(provider.capabilities).to include(
      operations: %i[analyze diff2 merge2 merge3],
      dialects: %i[yaml],
      backends: %i[psych],
      profiles: %i[source_preserving],
      role: :backend
    )
    expect(
      Ast::Merge.resolve_provider(
        provider_id: "ruby.yaml.psych",
        family: :yaml,
        dialect: :yaml,
        backend: :psych,
        profile_id: :source_preserving,
        operation: :merge3
      )
    ).to equal(Psych::Merge.merge_provider)
  end

  it "analyzes ordered top-level mapping entries through Psych AST attributes" do
    result = provider.analyze(source: "plain: value\nquoted: \"value\"\nnested:\n  enabled: true\n")

    expect(result).to include(ok: true, operation: :analyze)
    expect(result.dig(:analysis, :backend)).to eq("psych")
    expect(result.dig(:analysis, :entries).map { |entry| entry[:key] }).to eq(%w[plain quoted nested])
    expect(result.dig(:analysis, :entries, 1, :attributes, :attributes, :quoted)).to be(true)
    expect(result.fetch(:extensions)).to contain_exactly(
      hash_including(
        schema: "structuredmerge.extension/ruby-psych/v1",
        namespace: "ruby-psych",
        capabilities: %w[aliases anchors documents scalar-styles tags],
        payload: hash_including(native_tree_visibility: "provider_internal")
      )
    )
    expect(result.dig(:verification, :source_parsed)).to be(true)
  end

  def conflict_codes(result)
    result.fetch(:conflicts).map { |conflict| conflict.dig(:typed_record, :canonical, :code) }
  end

  it "returns the only changed side byte for byte" do
    [
      "---\r\nalpha: \"theirs\" # exact\r\n",
      "defaults: &defaults\n  enabled: true\ncopy: *defaults\n",
      "alpha: 1\nalpha: 2\n"
    ].each do |winner|
      result = provider.merge3(base_source: base, ours_source: base, theirs_source: winner)

      expect(result).to include(ok: true, output: winner)
      expect(result.fetch(:provider)).to include(provider_id: "ruby.yaml.psych", backend: :psych)
      expect(result.fetch(:verification)).to include(base_participated: true, rust_core: true)
    end
  end

  it "preserves ours layout and comments while importing theirs entries in order" do
    result = provider.merge3(base_source: base, ours_source: ours, theirs_source: theirs)

    expect(result).to include(
      ok: true,
      output: "# retained\nalpha: ours\nbeta: theirs\nours_only: left\ntheirs_only: right\n"
    )
    expect(result.dig(:verification, :output_reparsed)).to be(true)
  end

  it "preserves exact nested value fragments and scalar styles" do
    stable = "left:\n  value: base\nright: 'base'\n"
    left = "left:\n  value: ours\nright: 'base'\n"
    right = "left:\n  value: base\nright: \"theirs\"\n"
    result = provider.merge3(base_source: stable, ours_source: left, theirs_source: right)

    expect(result).to include(ok: true, output: "left:\n  value: ours\nright: \"theirs\"\n")
  end

  it "combines base-aware add edit and delete decisions" do
    result = provider.merge3(
      base_source: "delete: yes\nedit: base\nkeep: yes\n",
      ours_source: "edit: base\nkeep: yes\nours: added\n",
      theirs_source: "delete: yes\nedit: theirs\nkeep: yes\ntheirs: added\n"
    )

    expect(result).to include(
      ok: true,
      output: "edit: theirs\nkeep: yes\nours: added\ntheirs: added\n"
    )
  end

  it "keeps comment and value conflicts separate and uses Git's labels" do
    stable = "stable: true\n# value docs\nvalue: base\ntail: true\n"
    left = "stable: true\n# left docs\nvalue: ours\ntail: true\n"
    right = "stable: true\n# right docs\nvalue: theirs\ntail: true\n"
    result = provider.merge3(
      base_source: stable, ours_source: left, theirs_source: right, labels: {ours: "HEAD", theirs: "topic"}
    )

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to eq(<<~YAML)
      stable: true
      <<<<<<< HEAD
      # left docs
      ||||||| base
      # value docs
      =======
      # right docs
      >>>>>>> topic
      <<<<<<< HEAD
      value: ours
      ||||||| base
      value: base
      =======
      value: theirs
      >>>>>>> topic
      tail: true
    YAML
    expect(conflict_codes(result)).to eq(%w[merge.edit_edit merge.edit_edit])
  end

  it "reports divergent deletion and edit as a JSON-safe conflict" do
    result = provider.merge3(
      base_source: "stable: true\nvalue: base\n",
      ours_source: "stable: true\n",
      theirs_source: "stable: true\nvalue: theirs\n"
    )

    expect(result).to include(ok: false)
    expect(conflict_codes(result)).to eq(["merge.delete_edit"])
    expect { JSON.generate(result) }.not_to raise_error
  end

  it "merges edits beside anchors, documents and layout changes" do
    anchored = "defaults: &defaults\n  enabled: 1\ncopy: *defaults\nz: 1\n"
    documents = "---\na: 1\n---\nb: 1\n"

    expect(
      provider.merge3(
        base_source: anchored,
        ours_source: anchored.sub("enabled: 1", "enabled: 2"),
        theirs_source: anchored.sub("z: 1", "z: 2")
      )
    ).to include(ok: true, output: anchored.sub("enabled: 1", "enabled: 2").sub("z: 1", "z: 2"))
    expect(
      provider.merge3(
        base_source: documents,
        ours_source: documents.sub("a: 1", "a: 2"),
        theirs_source: documents.sub("b: 1", "b: 2")
      )
    ).to include(ok: true, output: documents.gsub("1", "2"))
    expect(
      provider.merge3(
        base_source: "# heading\nalpha: base\nbeta: base\n",
        ours_source: "# heading\n\nalpha: ours\nbeta: base\n",
        theirs_source: "# heading\nalpha: base\nbeta: theirs\n"
      )
    ).to include(ok: true, output: "# heading\n\nalpha: ours\nbeta: theirs\n")
  end

  it "refuses unsafe YAML in analysis" do
    {
      anchor: "defaults: &defaults\n  enabled: true\ncopy: *defaults\n",
      duplicate_key: "alpha: 1\nalpha: 2\n",
      multiple_documents: "---\nalpha: 1\n---\nbeta: 2\n",
      non_mapping_root: "- alpha\n- beta\n",
      directive: "%YAML 1.2\n---\nalpha: 1\n",
      flow_collection: "alpha: {nested: true}\n",
      structural_error: "? [alpha, beta]\n: value\n",
      parse_error: "alpha: [\n"
    }.each do |category, source|
      result = provider.analyze(source: source)

      expect(result).to include(ok: false, source_role: :source), category.to_s
      expect(result.fetch(:diagnostics)).to include(hash_including(category: category)), category.to_s
    end
  end

  it "rejects merge2 input the parser refuses" do
    result = provider.merge2(current_source: "alpha: 1\n", incoming_source: "alpha: [\n")

    expect(result).to include(ok: false)
    expect(result.fetch(:diagnostics)).to include(hash_including(category: :parse_error, blocking: true))
  end
end

RSpec.describe "Psych::Merge provider conformance" do
  subject(:provider) { Psych::Merge.merge_provider }

  before do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
  end

  def parsed_mapping(source)
    Psych.safe_load(source, aliases: false).to_a
  end

  let(:stable) { "stable: true\n" }
  let(:ours_add) { "stable: true\nours: left\n" }
  let(:theirs_add) { "stable: true\ntheirs: right\n" }
  let(:provider_conformance) do
    {
      dialect: :yaml,
      backend: :psych,
      profile_id: :source_preserving,
      role: :backend,
      requests: {
        analyze: {source: stable},
        diff2: {before_source: stable, after_source: ours_add},
        merge2: {current_source: ours_add, incoming_source: theirs_add},
        merge3: {base_source: stable, ours_source: ours_add, theirs_source: theirs_add}
      },
      # Core merges input its parser rejects as text, with a warning.
      parse_failures: false,
      base_adversarial_merge3: {
        request: {
          base_source: "obsolete: true\nstable: true\n",
          ours_source: "obsolete: true\nstable: true\n",
          theirs_source: stable
        },
        expected_value: parsed_mapping(stable)
      },
      parse_output: method(:parsed_mapping)
    }
  end

  it_behaves_like "Ast::Merge::ProviderConformance"
end
# rubocop:enable Metrics/BlockLength
