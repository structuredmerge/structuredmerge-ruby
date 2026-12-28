# frozen_string_literal: true

require "spec_helper"
require "json"
require "ast/merge/rspec/shared_examples"

# rubocop:disable Metrics/BlockLength -- provider safety cases exercise one public contract
RSpec.describe Citrus::Toml::Merge::Provider do
  subject(:provider) { described_class.new }

  let(:base) { "# retained\nalpha = \"base\"\nbeta = 1\n" }
  let(:ours) { "# retained\nalpha = 'ours'\nbeta = 1\nours_only = [1, 2]\n" }
  let(:theirs) { "# retained\nalpha = \"base\"\nbeta = 2_000\ntheirs_only = { enabled = true }\n" }

  def conflict_codes(result)
    result.fetch(:conflicts).map { |conflict| conflict.dig(:typed_record, :canonical, :code) }
  end

  it "advertises and auto-registers the exact Citrus TOML backend selector" do
    expect(provider).to have_attributes(provider_id: "ruby.toml.citrus", family: "toml")
    expect(provider.capabilities).to include(
      operations: %i[analyze diff2 merge2 merge3],
      dialects: %i[toml],
      backends: %i[citrus],
      profiles: %i[source_preserving],
      role: :backend
    )
    expect(
      Ast::Merge.resolve_provider(
        provider_id: "ruby.toml.citrus",
        family: :toml,
        dialect: :toml,
        backend: :citrus,
        profile_id: :source_preserving,
        operation: :merge3
      )
    ).to equal(Citrus::Toml::Merge.merge_provider)
  end

  it "analyzes ordered root pairs with source provenance and JSON-safe AST attributes" do
    result = provider.analyze(source: "plain = 'value'\narray = [1, 2]\ninline = { enabled = true }\n")

    expect(result).to include(ok: true, operation: :analyze)
    expect(result.dig(:analysis, :backend)).to eq("citrus")
    expect(result.dig(:analysis, :entries).map { |entry| entry[:key] }).to eq(%w[plain array inline])
    expect(result.dig(:analysis, :entries, 1, :attributes, :canonical_type)).to eq("array")
    expect(result.dig(:verification, :source_parsed)).to be(true)
    expect { JSON.generate(result) }.not_to raise_error
  end

  it "merges nested tables through the core walk" do
    fixture = JSON.parse(
      File.read(
        File.expand_path(
          "../../../../fixtures/toml/slice-720-advanced-leaf-merge/nested-table-leaf-merge.json",
          __dir__
        )
      ),
      symbolize_names: true
    )
    result = provider.merge2(
      current_source: fixture.fetch(:destination),
      incoming_source: fixture.fetch(:template)
    )

    expect(result).to include(ok: true, output: fixture.dig(:expected, :output))
    expect(result.dig(:provider, :backend)).to eq(:citrus)
  end

  it "preserves dotted keys, inline tables, arrays, and comments without duplicating parser-owned gaps" do
    fixture = JSON.parse(
      File.read(
        File.expand_path(
          "../../../../fixtures/toml/slice-721-formatting-preservation/dotted-inline-comments-arrays.json",
          __dir__
        )
      ),
      symbolize_names: true
    )
    result = provider.merge2(
      current_source: fixture.fetch(:destination),
      incoming_source: fixture.fetch(:template)
    )

    expect(result).to include(ok: true, output: fixture.dig(:expected, :output))
    expect(result.fetch(:output).scan("# local operator notes").length).to eq(1)
  end

  it "validates then copies an exact winner byte-for-byte" do
    winner = "alpha = 'theirs' # exact\r\n"
    result = provider.merge3(base_source: base, ours_source: base, theirs_source: winner)

    expect(result).to include(ok: true, output: winner)
  end

  it "preserves ours layout and imports exact independent edits and additions in theirs order" do
    result = provider.merge3(base_source: base, ours_source: ours, theirs_source: theirs)

    expect(result).to include(
      ok: true,
      output: "# retained\nalpha = 'ours'\nbeta = 2_000\nours_only = [1, 2]\ntheirs_only = { enabled = true }\n"
    )
    expect(result.fetch(:provider)).to include(provider_id: provider.provider_id)
    expect(result.fetch(:verification)).to include(output_reparsed: true, base_participated: true, rust_core: true)
  end

  it "preserves temporal values and alternate numeric spellings as exact entry fragments" do
    result = provider.merge3(
      base_source: "stable = true\n",
      ours_source: "stable = true\npublished = 1979-05-27T07:32:00Z\n",
      theirs_source: "stable = true\nmask = 0xDEAD_BEEF\n"
    )

    expect(result).to include(
      ok: true,
      output: "stable = true\npublished = 1979-05-27T07:32:00Z\nmask = 0xDEAD_BEEF\n"
    )
    expect { JSON.generate(result) }.not_to raise_error
  end

  it "combines base-aware additions edits and deletions" do
    result = provider.merge3(
      base_source: "delete = true\nedit = 'base'\nkeep = true\n",
      ours_source: "edit = 'base'\nkeep = true\nours = 'added'\n",
      theirs_source: "delete = true\nedit = \"theirs\"\nkeep = true\ntheirs = 1_000\n"
    )

    expect(result).to include(
      ok: true,
      output: "edit = \"theirs\"\nkeep = true\nours = 'added'\ntheirs = 1_000\n"
    )
  end

  it "localizes edit/edit and delete/edit conflicts" do
    stable = "stable = true\n# value docs\nvalue = 'base'\ntail = true\n"
    left = "stable = true\n# left docs\nvalue = 'ours'\ntail = true\n"
    right = "stable = true\n# right docs\nvalue = 'theirs'\ntail = true\n"
    edit = provider.merge3(base_source: stable, ours_source: left, theirs_source: right)
    deletion = provider.merge3(
      base_source: "stable = true\nvalue = 'base'\n",
      ours_source: "stable = true\n",
      theirs_source: "stable = true\nvalue = 'theirs'\n"
    )

    expect(edit).to include(ok: false)
    expect(edit.fetch(:conflicted_output)).to start_with("stable = true\n<<<<<<< ours\n")
    expect(conflict_codes(edit)).to eq(%w[merge.edit_edit merge.edit_edit])
    expect(deletion).to include(ok: false)
    expect(conflict_codes(deletion)).to eq(["merge.delete_edit"])
    expect(deletion.fetch(:conflicted_output)).to start_with("stable = true\n<<<<<<< ours\n")
    expect { JSON.generate(deletion) }.not_to raise_error
  end

  it "keeps comment and value conflicts separate" do
    result = provider.merge3(
      base_source: "# heading\nvalue = 'base'\n",
      ours_source: "# ours heading\nvalue = 'ours'\n",
      theirs_source: "# theirs heading\nvalue = 'theirs'\n"
    )

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to eq(<<~TOML)
      <<<<<<< ours
      # ours heading
      ||||||| base
      # heading
      =======
      # theirs heading
      >>>>>>> theirs
      <<<<<<< ours
      value = 'ours'
      ||||||| base
      value = 'base'
      =======
      value = 'theirs'
      >>>>>>> theirs
    TOML
  end

  it "renders conflicts with the requested marker width and labels" do
    result = provider.merge3(
      base_source: "value = 1\n", ours_source: "value = 2\n", theirs_source: "value = 3\n",
      conflict_marker_size: "9", labels: {ours: "HEAD", theirs: "topic"}
    )

    expect(result.fetch(:conflicted_output)).to eq(
      "#{"<" * 9} HEAD\nvalue = 2\n#{"|" * 9} base\nvalue = 1\n" \
      "#{"=" * 9}\nvalue = 3\n#{">" * 9} topic\n"
    )
  end

  it "merges independent edits inside tables and arrays of tables" do
    ["[alpha]\nleft = 1\nright = 1\n", "[[alpha]]\nleft = 1\nright = 1\n"].each do |source|
      result = provider.merge3(
        base_source: source,
        ours_source: source.sub("left = 1", "left = 2"),
        theirs_source: source.sub("right = 1", "right = 2")
      )

      expect(result).to include(ok: true, output: source.gsub("= 1", "= 2"))
    end
  end

  it "refuses to merge a duplicate key" do
    result = provider.merge3(base_source: base, ours_source: "alpha = 1\nalpha = 2\n", theirs_source: ours)

    expect(result).to include(ok: false)
    expect(result.fetch(:diagnostics)).to include(hash_including(code: "toml.conflicting_definition"))
  end

  it "takes a one-sided table change" do
    table = "[alpha]\nbeta = 1\n"
    result = provider.merge3(base_source: base, ours_source: base, theirs_source: table)

    expect(result).to include(ok: true, output: table, diagnostics: [])
  end

  it "attributes parse and structural errors to the exact source role" do
    merge3 = provider.merge3(base_source: base, ours_source: "broken = [\n", theirs_source: ours)
    merge2 = provider.merge2(current_source: "alpha = 1\n", incoming_source: "broken = [\n")

    expect(merge3).to include(ok: false, source_role: :ours)
    expect(merge3.fetch(:diagnostics)).to include(hash_including(category: :parse_error, source_role: :ours))
    expect(merge2).to include(ok: false, source_role: :incoming)
    expect(merge2.fetch(:diagnostics)).to include(hash_including(category: :parse_error, source_role: :incoming))
  end
end

RSpec.describe "Citrus::Toml::Merge provider conformance" do
  subject(:provider) { Citrus::Toml::Merge.merge_provider }

  def parsed_root_pairs(source)
    TreeHaver.with_backend("citrus") do
      analysis = Toml::Merge::FileAnalysis.new(source)
      raise analysis.errors.map(&:to_s).join("; ") unless analysis.valid?

      analysis.root_pairs.to_h { |pair| [pair.key_name, pair.value_node.text] }
    end
  end

  let(:stable) { "stable = true\n" }
  let(:ours_add) { "stable = true\nours = 'left'\n" }
  let(:theirs_add) { "stable = true\ntheirs = \"right\"\n" }
  let(:provider_conformance) do
    {
      dialect: :toml,
      backend: :citrus,
      profile_id: :source_preserving,
      role: :backend,
      requests: {
        analyze: {source: stable},
        diff2: {before_source: stable, after_source: ours_add},
        merge2: {current_source: ours_add, incoming_source: theirs_add},
        merge3: {base_source: stable, ours_source: ours_add, theirs_source: theirs_add}
      },
      invalid_merge3: {
        base_source: stable,
        ours_source: "broken = [\n",
        theirs_source: theirs_add,
        source_role: :ours
      },
      base_adversarial_merge3: {
        request: {
          base_source: "obsolete = true\nstable = true\n",
          ours_source: "obsolete = true\nstable = true\n",
          theirs_source: stable
        },
        expected_value: parsed_root_pairs(stable)
      },
      parse_output: method(:parsed_root_pairs)
    }
  end

  it_behaves_like "Ast::Merge::ProviderConformance"
end
# rubocop:enable Metrics/BlockLength
