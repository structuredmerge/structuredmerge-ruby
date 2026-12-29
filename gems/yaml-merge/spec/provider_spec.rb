# frozen_string_literal: true

require "spec_helper"
require "ast/merge/rspec/shared_examples"

# rubocop:disable Metrics/BlockLength -- workflow behavior and shared provider conformance form one surface
RSpec.describe Yaml::Merge::Provider do
  subject(:provider) { described_class.new }

  before do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
  end

  let(:theirs) { "stable: true\ntheirs: right\n" }
  let(:ours) { "obsolete: true\nstable: true\nours: left\n" }
  let(:base) { "obsolete: true\nstable: true\n" }
  let(:backend) { :"kreuzberg-language-pack" }

  it "does not treat a Rust parser or crate as a Rust merge-operation provider" do
    result = Ast::Merge.dispatch_provider(
      :merge3,
      provider_id: "rust.yaml",
      family: :yaml,
      dialect: :yaml,
      backend: :rust_tslp,
      profile_id: :source_preserving,
      base_source: "base",
      ours_source: "ours",
      theirs_source: "theirs"
    )

    expect(result).to include(operation: :merge3, ok: false)
    expect(result.fetch(:diagnostics)).to include(hash_including(category: :unsupported_capability))
  end

  it "is the registered TSLP YAML workflow provider" do
    expect(provider).to have_attributes(provider_id: "ruby.yaml", family: "yaml")
    expect(provider.capabilities).to include(
      operations: %i[analyze diff2 merge2 merge3],
      dialects: %i[yaml],
      backends: [backend],
      profiles: %i[source_preserving],
      role: :workflow
    )
    expect(
      Ast::Merge.resolve_provider(
        provider_id: "ruby.yaml",
        family: :yaml,
        dialect: :yaml,
        backend: backend,
        profile_id: :source_preserving,
        operation: :merge3
      )
    ).to equal(Yaml::Merge.merge_provider)
  end

  it "shares its analysis engine with parser-specific YAML providers" do
    expect(described_class.superclass).to equal(Yaml::Merge::SourcePreservingProvider)
  end

  it "keeps independent three-way additions and a one-sided deletion" do
    result = provider.merge3(base_source: base, ours_source: ours, theirs_source: theirs)

    expect(result).to include(ok: true, output: "stable: true\nours: left\ntheirs: right\n")
    expect(result.fetch(:provider)).to include(provider_id: "ruby.yaml", backend: backend)
    expect(result.fetch(:verification)).to include(base_participated: true, output_reparsed: true, rust_core: true)
  end

  it "renders conflicts with the marker width and labels Git passes" do
    result = provider.merge3(
      base_source: "stable: true\nvalue: 0\n",
      ours_source: "stable: true\nvalue: 1\n",
      theirs_source: "stable: true\nvalue: 2\n",
      backend: backend,
      path_name: "config.yml",
      conflict_marker_size: "9",
      labels: {ours: "HEAD", theirs: "topic"}
    )

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to eq(
      "stable: true\n#{"<" * 9} HEAD\nvalue: 1\n#{"|" * 9} base\nvalue: 0\n#{"=" * 9}\nvalue: 2\n#{">" * 9} topic\n"
    )
  end

  it "merges input the parser rejects as text and warns about it" do
    result = provider.merge3(base_source: base, ours_source: "broken: [\n", theirs_source: theirs)

    expect(result).to include(ok: false)
    expect(result.fetch(:diagnostics)).to include(
      hash_including(category: :parse_error, severity: :warning, blocking: false)
    )
  end

  it "preserves comments and blank gaps when merging a source with itself" do
    source = "# retained\n\nstable: true # inline\n"

    expect(provider.merge2(incoming_source: source, current_source: source)).to include(ok: true, output: source)
  end

  it "does not report mapping order or formatting as a semantic diff" do
    result = provider.diff2(
      before_source: "a: 1\nb: 2\n",
      after_source: "b: 2\na: 1\n"
    )

    expect(result).to include(ok: true, changes: [])
  end

  it "recursively adds template-only mapping leaves while retaining destination values" do
    incoming = <<~YAML
      patient:
        name:
          given: Pat
          family: Template
        active: false
    YAML
    current = <<~YAML
      patient:
        name:
          family: Destination
        active: true
    YAML
    expected = <<~YAML
      patient:
        name:
          given: Pat
          family: Destination
        active: true
    YAML

    result = provider.merge2(incoming_source: incoming, current_source: current)

    expect(result).to include(ok: true, output: expected)
  end
end

RSpec.describe "Yaml::Merge workflow provider conformance" do
  subject(:provider) { Yaml::Merge.merge_provider }

  let(:stable) { "obsolete: true\nstable: true\n" }
  let(:provider_conformance) do
    {
      dialect: :yaml,
      backend: :"kreuzberg-language-pack",
      profile_id: :source_preserving,
      role: :workflow,
      requests: {
        analyze: {source: stable},
        diff2: {before_source: stable, after_source: "obsolete: true\nstable: false\n"},
        merge2: {current_source: stable, incoming_source: "added: true\n"},
        merge3: {
          base_source: stable,
          ours_source: "#{stable}ours: left\n",
          theirs_source: "#{stable}theirs: right\n"
        }
      },
      # Core merges input its parser rejects as text, with a warning.
      parse_failures: false,
      base_adversarial_merge3: {
        request: {
          base_source: stable,
          ours_source: stable,
          theirs_source: "stable: true\n"
        },
        expected_value: {"stable" => true}
      },
      parse_output: lambda { |source|
        result = Yaml::Merge.parse_yaml(source, "yaml", backend: "kreuzberg-language-pack")
        result.dig(:analysis, :document)
      }
    }
  end

  it_behaves_like "Ast::Merge::ProviderConformance"
end
# rubocop:enable Metrics/BlockLength
