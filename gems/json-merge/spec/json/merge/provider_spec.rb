# frozen_string_literal: true

require "spec_helper"

# rubocop:disable Metrics/BlockLength -- all portable provider operations share one fixture surface
RSpec.describe Json::Merge::Provider do
  subject(:provider) { described_class.new }

  let(:base) do
    <<~JSON
      {
        "shared": true
      }
    JSON
  end
  let(:ours) do
    <<~JSON
      {
        "shared": true,
        "ours": 1
      }
    JSON
  end
  let(:theirs) do
    <<~JSON
      {
        "shared": true,
        "theirs": 2
      }
    JSON
  end

  it "exposes the complete portable provider capabilities" do
    expect(provider.provider_id).to eq("ruby.json")
    expect(provider.capabilities).to include(
      operations: %i[analyze diff2 merge2 merge3],
      dialects: %i[json jsonc json5],
      role: :workflow
    )
  end

  it "registers as the JSON-family workflow provider after dialect conformance loads" do
    Json::Merge.register_provider!(replace: true)
    resolved = Ast::Merge.resolve_provider(
      family: :json,
      operation: :merge3,
      dialect: :json5,
      backend: provider.capabilities.fetch(:backends).first,
      profile_id: :source_preserving
    )

    expect(resolved).to equal(Json::Merge.merge_provider)
  end

  it "analyzes a selected JSON-family dialect" do
    result = provider.analyze(source: "// retained\n{\"value\": true,}\n", dialect: :jsonc)

    expect(result).to include(ok: true, operation: :analyze)
    expect(result.dig(:analysis, :dialect)).to eq("jsonc")
  end

  it "reports semantic two-way changes" do
    result = provider.diff2(
      before_source: '{"value": 1}',
      after_source: '{"value": 2}',
      dialect: :json
    )

    expect(result).to include(ok: true, operation: :diff2)
    expect(result.fetch(:changes)).to contain_exactly(
      {path: "/value", ours: :unchanged, theirs: :edited}
    )
  end

  def conflict_codes(result)
    result.fetch(:conflicts).map { |conflict| conflict.dig(:typed_record, :canonical, :code) }
  end

  it "merges template members into the current source through the core walk" do
    result = provider.merge2(
      incoming_source: "{\"incoming\": true}\n",
      current_source: "// retained\n{\"current\": true,}\n",
      dialect: :jsonc
    )

    expect(result).to include(ok: true, operation: :merge2)
    expect(result.fetch(:output)).to include("// retained", '"incoming": true', '"current": true')
    expect(result.fetch(:provider)).to include(provider_id: "ruby.json", backend: :"kreuzberg-language-pack")
    expect(result.fetch(:verification)).to include(output_reparsed: true, rust_core: true)
  end

  it "returns theirs exactly when only theirs changed" do
    result = provider.merge3(base_source: base, ours_source: base, theirs_source: theirs, dialect: :json)

    expect(result).to include(ok: true, operation: :merge3, output: theirs, conflicts: [])
    expect(result.fetch(:verification)).to include(base_participated: true, output_reparsed: true, rust_core: true)
  end

  it "keeps independent object additions from both sides" do
    result = provider.merge3(base_source: base, ours_source: ours, theirs_source: theirs, dialect: :json)

    expect(result).to include(
      ok: true, output: "{\n  \"shared\": true,\n  \"ours\": 1,\n  \"theirs\": 2\n}\n"
    )
  end

  it "keeps one side's JSONC comment edit beside independent additions" do
    result = provider.merge3(
      base_source: "// base\n{\"shared\": true,}\n",
      ours_source: "// ours retained\n{\"shared\": true, \"ours\": 1,}\n",
      theirs_source: "// base\n{\"shared\": true, \"theirs\": 2,}\n",
      dialect: :jsonc
    )

    expect(result).to include(
      ok: true, output: "// ours retained\n{\"shared\": true, \"ours\": 1,\"theirs\": 2,}\n"
    )
  end

  it "conflicts when both sides change one comment differently" do
    result = provider.merge3(
      base_source: "// base\n{\"shared\": true}\n",
      ours_source: "// ours\n{\"shared\": true}\n",
      theirs_source: "// theirs\n{\"shared\": true}\n",
      dialect: :jsonc
    )

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to eq(
      "<<<<<<< ours\n// ours\n{\"shared\": true}\n||||||| base\n// base\n{\"shared\": true}\n" \
      "=======\n// theirs\n{\"shared\": true}\n>>>>>>> theirs\n"
    )
  end

  it "does not restore a member that one side deleted" do
    result = provider.merge3(
      base_source: "{\n  \"remove\": true,\n  \"value\": 0\n}\n",
      ours_source: "{\n  \"value\": 0\n}\n",
      theirs_source: "{\n  \"remove\": true,\n  \"value\": 1\n}\n",
      dialect: :json
    )

    expect(result).to include(ok: true, output: "{\n  \"value\": 1\n}\n")
  end

  it "keeps commas valid when theirs edits the member that ours adds after" do
    result = provider.merge3(
      base_source: "{\n  \"a\": 1,\n  \"b\": 2\n}\n",
      ours_source: "{\n  \"a\": 1,\n  \"b\": 2,\n  \"c\": 3\n}\n",
      theirs_source: "{\n  \"a\": 1,\n  \"b\": 20\n}\n",
      dialect: :json
    )

    expect(result).to include(ok: true, output: "{\n  \"a\": 1,\n  \"b\": 20,\n  \"c\": 3\n}\n")
  end

  it "merges members that share one line without reformatting them" do
    result = provider.merge3(
      base_source: '{"a":1,"b":2}',
      ours_source: '{"a":1,"b":2,"c":3}',
      theirs_source: '{"a":1,"b":20}',
      dialect: :json
    )

    expect(result).to include(ok: true, output: '{"a":1,"b":20,"c":3}')
  end

  it "preserves JSON5 key, quote, comment, and trailing-comma syntax" do
    result = provider.merge3(
      base_source: "{\n  stable: 'base',\n}\n",
      ours_source: "{\n  // ours retained\n  stable: 'base',\n  ours: 'left',\n}\n",
      theirs_source: "{\n  stable: 'base',\n  theirs: 'right',\n}\n",
      dialect: :json5
    )

    expect(result).to include(
      ok: true, output: "{\n  // ours retained\n  stable: 'base',\n  ours: 'left',\n  theirs: 'right',\n}\n"
    )
  end

  it "conflicts on the whole line when an object holds everything on it" do
    result = provider.merge3(
      base_source: '{"value":0}', ours_source: '{"value":1}', theirs_source: '{"value":2}', dialect: :json
    )

    expect(result).to include(ok: false, output: nil)
    expect(result.fetch(:conflicted_output)).to eq(
      "<<<<<<< ours\n{\"value\":1}\n||||||| base\n{\"value\":0}\n=======\n{\"value\":2}\n>>>>>>> theirs\n"
    )
    expect(conflict_codes(result)).to eq(["merge.edit_edit"])
  end

  it "localizes conflicts and honors the marker width and labels Git passes" do
    source = "{\n  \"stable\": true,\n  \"value\": 0\n}\n"
    result = provider.merge3(
      base_source: source,
      ours_source: source.sub("0", "1"),
      theirs_source: source.sub("0", "2"),
      dialect: :json,
      path_name: "config.json",
      conflict_marker_size: "10",
      labels: {ours: "HEAD", theirs: "topic"}
    )

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to eq(
      "{\n  \"stable\": true,\n#{"<" * 10} HEAD\n  \"value\": 1\n#{"|" * 10} base\n  \"value\": 0\n" \
      "#{"=" * 10}\n  \"value\": 2\n#{">" * 10} topic\n}\n"
    )
  end

  it "localizes delete/edit conflicts with an explicit empty side" do
    result = provider.merge3(
      base_source: "{\n  \"value\": 0,\n  \"stable\": true\n}\n",
      ours_source: "{\n  \"stable\": true,\n  \"ours\": 1\n}\n",
      theirs_source: "{\n  \"value\": 2,\n  \"stable\": true\n}\n",
      dialect: :json
    )

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to eq(
      "{\n<<<<<<< ours\n||||||| base\n  \"value\": 0,\n=======\n  \"value\": 2,\n>>>>>>> theirs\n" \
      "  \"stable\": true,\n  \"ours\": 1\n}\n"
    )
    expect(conflict_codes(result)).to eq(["merge.delete_edit"])
  end

  it "merges input the parser rejects as text and warns about it" do
    result = provider.merge3(base_source: base, ours_source: "{broken", theirs_source: theirs, dialect: :json)

    expect(result).to include(ok: false)
    expect(result.fetch(:conflicted_output)).to include("<<<<<<< ours\n{broken\n")
    expect(result.fetch(:diagnostics)).to include(
      hash_including(category: :parse_error, severity: :warning, blocking: false)
    )
  end
end
# rubocop:enable Metrics/BlockLength

# rubocop:disable Metrics/AbcSize, Metrics/BlockLength, Metrics/MethodLength, Style/HashLikeCase -- dialect fixtures stay explicit
RSpec.describe "Json::Merge provider conformance" do
  subject(:provider) { Json::Merge.merge_provider }

  def conformance_sources(dialect)
    case dialect
    when :json
      {
        base: "{\"obsolete\": true, \"stable\": true}\n",
        theirs: "{\"stable\": true}\n",
        stable: "{\"stable\": true}\n",
        ours_add: "{\"stable\": true, \"ours\": 1}\n",
        theirs_add: "{\"stable\": true, \"theirs\": 2}\n"
      }
    when :jsonc
      {
        base: "// base\n{\n  \"obsolete\": true,\n  \"stable\": true,\n}\n",
        theirs: "// theirs\n{\n  \"stable\": true,\n}\n",
        stable: "// stable\n{\n  \"stable\": true,\n}\n",
        ours_add: "// stable\n{\n  \"stable\": true,\n  \"ours\": 1,\n}\n",
        theirs_add: "// stable\n{\n  \"stable\": true,\n  \"theirs\": 2,\n}\n"
      }
    when :json5
      {
        base: "{\n  obsolete: true,\n  stable: 'base',\n}\n",
        theirs: "{\n  stable: 'base',\n}\n",
        stable: "{\n  stable: 'base',\n}\n",
        ours_add: "{\n  stable: 'base',\n  ours: 'left',\n}\n",
        theirs_add: "{\n  stable: 'base',\n  theirs: 'right',\n}\n"
      }
    end
  end

  def conformance_for(dialect)
    sources = conformance_sources(dialect)
    {
      dialect: dialect,
      backend: provider.capabilities.fetch(:backends).first,
      profile_id: :source_preserving,
      role: :workflow,
      requests: {
        analyze: {source: sources.fetch(:stable)},
        diff2: {before_source: sources.fetch(:stable), after_source: sources.fetch(:ours_add)},
        merge2: {current_source: sources.fetch(:ours_add), incoming_source: sources.fetch(:theirs_add)},
        merge3: {
          base_source: sources.fetch(:stable),
          ours_source: sources.fetch(:ours_add),
          theirs_source: sources.fetch(:theirs_add)
        }
      },
      # Core merges input its parser rejects as text, with a warning.
      parse_failures: false,
      base_adversarial_merge3: {
        request: {
          base_source: sources.fetch(:base),
          ours_source: sources.fetch(:base),
          theirs_source: sources.fetch(:theirs)
        },
        expected_value: Json::Merge.json_value_for_source(sources.fetch(:theirs), dialect: dialect)
      },
      parse_output: lambda { |source|
        Json::Merge.json_value_for_source(source, dialect: dialect)
      }
    }
  end

  %i[json jsonc json5].each do |dialect|
    context "with #{dialect}" do
      let(:provider_conformance) { conformance_for(dialect) }

      it_behaves_like "Ast::Merge::ProviderConformance"
    end
  end
end
# rubocop:enable Metrics/AbcSize, Metrics/BlockLength, Metrics/MethodLength, Style/HashLikeCase
