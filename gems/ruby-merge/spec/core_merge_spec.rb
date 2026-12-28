# frozen_string_literal: true

require "spec_helper"
require "json"

# rubocop:disable Metrics/BlockLength -- one table of canonical merges
RSpec.describe "Ruby::Merge.merge_ruby" do
  before do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    skip "Compiled core parser is unavailable" unless Ruby::Merge::TypedCoreProvider.available?
  end

  def fixture(path)
    JSON.parse(File.read(File.expand_path("../../../../fixtures/ruby/#{path}.json", __dir__)), symbolize_names: true)
  end

  def merge(template, destination, **options)
    Ruby::Merge.merge_ruby(template, destination, "ruby", **options)
  end

  %w[
    slice-287-merge/module-merge
    slice-941-template-only-class-method-merge/class-method-merge
    slice-942-template-only-method-visibility-ordering/public-method-before-private-section
    slice-943-nested-class-method-merge/nested-class-method-merge
    slice-944-template-only-nested-declaration-merge/template-only-nested-class-merge
    slice-945-template-owned-private-method-merge/private-method-section-merge
    slice-946-existing-private-section-method-merge/private-method-into-existing-section
    slice-947-template-owned-protected-method-merge/protected-method-section-merge
    slice-948-existing-protected-section-method-merge/protected-method-into-existing-section
    slice-949-template-public-method-merge/public-method-without-marker
    slice-951-template-only-class-constant-merge/template-only-class-constant
    slice-954-nested-class-constant-merge/nested-class-constant-merge
    slice-957-visibility-moved-method-detection/visibility-moved-method-detection
    slice-968-merge-move-detection-report/merge-move-detection-report
    slice-969-move-detection-destination-order-policy/move-detection-destination-order-policy
    slice-980-same-owner-intra-owner-merge/method-body-destination-wins
    slice-988-interstitial-require-merge/require-ordering-interstitial-merge
    slice-991-file-edge-merge/file-edge-merge
  ].each do |path|
    it "matches #{path}" do
      example = fixture(path)
      expected = example.dig(:expected, :merge) || example.fetch(:expected)

      expect(merge(example.fetch(:template), example.fetch(:destination))).to include(
        ok: true, output: expected.fetch(:output), policies: [{surface: "array", name: "destination_preferred_array"}]
      )
    end
  end

  # The walk descends into neither hash literals nor percent arrays, and drops
  # what only the template's bracketed array has. Template merges must add it.
  %w[
    slice-720-advanced-leaf-merge/class-hash-leaf-merge
    slice-952-class-array-constant-merge/class-array-constant-merge
    slice-953-multiline-array-constant-merge/multiline-array-constant-merge
    slice-962-multiline-array-no-trailing-comma-merge/multiline-array-no-trailing-comma-merge
    slice-963-percent-word-array-constant-merge/percent-word-array-constant-merge
    slice-964-hash-constant-destination-style-merge/hash-constant-destination-style-merge
    slice-965-hash-rocket-constant-merge/hash-rocket-constant-merge
    slice-966-string-hash-rocket-constant-merge/string-hash-rocket-constant-merge
    slice-967-uppercase-percent-array-constant-merge/uppercase-percent-array-constant-merge
    slice-971-multiline-hash-trailing-comma-merge/multiline-hash-trailing-comma-merge
    slice-972-percent-array-alternate-delimiter-merge/percent-array-alternate-delimiter-merge
    slice-973-percent-array-custom-delimiter-merge/percent-array-custom-delimiter-merge
    slice-974-hash-predicate-bang-key-merge/hash-predicate-bang-key-merge
    slice-975-hash-quoted-label-key-merge/hash-quoted-label-key-merge
  ].each do |path|
    it "adds the template's collection items in #{path}" do
      pending "the Ruby walk in core does not add template-only collection items yet"
      example = fixture(path)

      expect(merge(example.fetch(:template), example.fetch(:destination))[:output]).to eq(example.dig(:expected, :output))
    end
  end

  # A template-only child follows the sibling before it in the template, and
  # comes first when the template has none there.
  {
    "after the shared sibling above it" => [
      "class A\n  def a = 1\n\n  def t = 1\nend\n",
      "class A\n  def a = 1\n\n  def d = 1\nend\n",
      "class A\n  def a = 1\n\n  def t = 1\n\n  def d = 1\nend\n"
    ],
    "first when no sibling above it is shared" => [
      "class A\n  def self.call = new.call\nend\n",
      "class A\n  def call = 1\nend\n",
      "class A\n  def self.call = new.call\n  def call = 1\nend\n"
    ],
    "beside a declaration of another kind" => [
      "module Config\nend\n",
      "class Config\nend\n",
      "module Config\nend\nclass Config\nend\n"
    ],
    "with its require calls" => [
      "require \"set\"\n",
      "require \"json\"\n",
      "require \"set\"\nrequire \"json\"\n"
    ],
    "among top-level calls" => [
      "source \"https://gem.coop\"\ngem \"rake\"\n",
      "source \"https://gem.coop\"\ngem \"rspec\"\n",
      "source \"https://gem.coop\"\ngem \"rake\"\ngem \"rspec\"\n"
    ]
  }.each do |place, (template, destination, output)|
    it "puts a template addition #{place}" do
      expect(merge(template, destination)).to include(ok: true, output: output)
    end
  end

  it "keeps a template's private methods away from the destination's public ones inside a block" do
    template = "module M\n  included do\n    private\n\n    def sec = 1\n  end\nend\n"
    destination = "module M\n  included do\n    def pub = 1\n  end\nend\n"

    expect(merge(template, destination)[:output]).to eq(
      "module M\n  included do\n    def pub = 1\n    private\n\n    def sec = 1\n  end\nend\n"
    )
  end

  it "keeps coverage directives and rescued requires once" do
    template = "begin\n  require \"kettle/dev\"\nrescue LoadError\nend\n"
    destination = "# simplecov:disable\nbegin\n  require \"kettle/dev\"\nrescue LoadError\nend\n# simplecov:enable\n"

    expect(merge(template, destination)).to include(ok: true, output: destination)
  end

  it "names the input that does not parse" do
    %w[invalid-template invalid-destination].each do |name|
      example = fixture("slice-287-merge/#{name}")
      result = merge(example.fetch(:template), example.fetch(:destination))

      expect(result[:ok]).to be(false)
      expect(result[:diagnostics].map { |entry| entry.slice(:severity, :category) }).to eq(
        example.dig(:expected, :diagnostics)
      )
    end
  end

  it "rejects a dialect or backend the walk does not have" do
    [merge("", "", backend: "prism"), Ruby::Merge.merge_ruby("", "", "crystal")].each do |result|
      expect(result).to include(ok: false, diagnostics: [hash_including(category: "unsupported_feature")])
    end
  end

  it "passes the merge options of each operation to core" do
    provider = Ruby::Merge::TypedCoreProvider.new
    preferred = provider.merge2(incoming_source: "gem \"a\", \"2\"\ngem \"b\"\n", current_source: "gem \"a\", \"1\"\n",
      preference: :template, add_template_only_nodes: false)
    conflicted = provider.merge3(base_source: "A = 1\n", ours_source: "A = 2\n", theirs_source: "A = 3\n",
      labels: {ours: "HEAD", theirs: "topic"}, conflict_marker_size: "9")

    expect(preferred).to include(ok: true, output: "gem \"a\", \"2\"\n")
    expect(conflicted.fetch(:conflicted_output)).to start_with("#{"<" * 9} HEAD\n").and end_with("#{">" * 9} topic\n")
    expect(provider.merge2(incoming_source: "", current_source: "", labels: {})).to include(ok: false)
  end
end
# rubocop:enable Metrics/BlockLength
