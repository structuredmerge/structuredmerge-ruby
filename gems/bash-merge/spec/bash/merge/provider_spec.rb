# frozen_string_literal: true

require "spec_helper"
require "json"
require "ast/merge/rspec/shared_examples"

# rubocop:disable Metrics/BlockLength -- provider safety boundaries are one executable contract
RSpec.describe Bash::Merge::Provider do
  subject(:provider) { described_class.new }

  let(:base) do
    <<~BASH
      #!/usr/bin/env bash
      shared() {
        echo base
      }
    BASH
  end

  it "registers the exact Bash workflow selector with every provider operation" do
    expect(provider).to have_attributes(provider_id: "ruby.bash", family: "bash")
    expect(provider.capabilities).to include(
      operations: %i[analyze diff2 merge2 merge3],
      dialects: %i[bash],
      backends: [:"kreuzberg-language-pack"],
      profiles: %i[source_preserving],
      role: :workflow
    )
    expect(
      Ast::Merge.resolve_provider(
        provider_id: "ruby.bash",
        family: :bash,
        dialect: :bash,
        backend: :"kreuzberg-language-pack",
        profile_id: :source_preserving,
        operation: :merge3
      )
    ).to equal(Bash::Merge.merge_provider)
  end

  it "analyzes stable function, assignment, and literal test identities and emits JSON-ready diffs" do
    source = "VALUE=one\nalpha() { echo alpha; }\ntest_expect_success 'works' 'echo one'\n"
    signatures = provider.analyze(source: source).dig(:analysis, :declarations).map { |item| item.fetch(:signature) }
    result = provider.diff2(before_source: source, after_source: source.gsub("one", "two"))

    expect(signatures).to eq(
      [
        [:variable_assignment, "VALUE"],
        [:function, "alpha"],
        [:test_harness_call, :test_expect_success, "'works'"]
      ]
    )
    expect(result.fetch(:changes)).to contain_exactly(
      hash_including(path: include("variable_assignment"), change: :edited),
      hash_including(path: include("test_harness_call"), change: :edited)
    )
    expect { JSON.generate(Ast::Merge.json_ready(result)) }.not_to raise_error
  end

  it "analyzes repeated unstable owners and diffs their semantic edits positionally" do
    source = "printf '%s' repeated\nprintf '%s' repeated\nif ready; then echo base; fi\n"
    analysis = provider.analyze(source: source)
    result = provider.diff2(before_source: source, after_source: source.sub("echo base", "echo changed"))

    expect(analysis.dig(:analysis, :declarations).map { |item| item.fetch(:signature) }).to eq(
      [
        [:command, "printf", ["'%s'", "repeated"], nil],
        [:command, "printf", ["'%s'", "repeated"], nil],
        [:if_statement, nil]
      ]
    )
    expect(result.fetch(:changes)).to contain_exactly(hash_including(change: :edited))
  end

  it "implements merge2 and a true base-aware merge3 with exact source fragments" do
    incoming = "#{base}incoming() { echo incoming; }\n"
    expect(provider.merge2(current_source: base, incoming_source: incoming)).to include(
      ok: true,
      operation: :merge2,
      output: incoming
    )

    ours = "#{base}ours() { echo ours; }\n"
    theirs = base.sub("echo base", "echo theirs")
    result = provider.merge3(base_source: base, ours_source: ours, theirs_source: theirs)

    expect(result).to include(ok: true, output: ours.sub("echo base", "echo theirs"))
    expect(result.fetch(:verification)).to include(
      output_reparsed: true,
      structural_equivalence: true,
      base_participated: true
    )
  end

  it "attests base participation by honoring a base deletion" do
    old_base = "#{base}obsolete() { echo old; }\n"
    result = provider.merge3(
      base_source: old_base,
      ours_source: "#{old_base}ours() { echo ours; }\n",
      theirs_source: base
    )

    expect(result).to include(ok: true)
    expect(result.fetch(:output)).not_to include("obsolete")
    expect(result.dig(:verification, :base_participated)).to be(true)
  end

  it "merges independent function edits while preserving comments and the shebang exactly" do
    two_functions = <<~BASH
      #!/usr/bin/env bash
      # executable preamble
      alpha() { echo alpha; }
      beta() { echo beta; }
    BASH
    result = provider.merge3(
      base_source: two_functions,
      ours_source: two_functions.sub("echo alpha", "echo ours"),
      theirs_source: two_functions.sub("echo beta", "echo theirs")
    )

    expect(result).to include(ok: true)
    expect(result.fetch(:output)).to eq(
      two_functions.sub("echo alpha", "echo ours").sub("echo beta", "echo theirs")
    )
  end

  it "keeps assignment ownership distinct from command and compound-statement boundaries" do
    structural = <<~BASH
      VALUE=base
      export VALUE
      printf '%s' "$VALUE" | cat
      if test -n "$VALUE"; then echo set; fi
    BASH
    result = provider.merge3(
      base_source: structural,
      ours_source: structural.sub("VALUE=base", "VALUE=ours"),
      theirs_source: "#{structural}added() { :; }\n"
    )

    expect(result).to include(ok: true)
    expect(result.fetch(:output)).to include("VALUE=ours\n", "export VALUE\n", "| cat\n", "if test")

    command_edit = provider.merge3(
      base_source: structural,
      ours_source: structural.sub("export VALUE", "export OTHER"),
      theirs_source: "#{structural}added() { :; }\n"
    )
    expect(command_edit).to include(
      ok: true, output: "#{structural.sub("export VALUE", "export OTHER")}added() { :; }\n"
    )
  end

  it "preserves a one-sided exact winner byte for byte, including no final newline" do
    exact = "chosen( ) {\n  printf '%s' chosen\n}".chomp
    result = provider.merge3(base_source: base, ours_source: base, theirs_source: exact)

    expect(result).to include(ok: true, output: exact)
    expect(result.fetch(:verification)).to include(structural_equivalence: true)
  end

  it "takes a one-sided revision with repeated commands and a heredoc byte for byte" do
    exact = "printf '%s' repeated\nprintf '%s' repeated\ncat <<EOF\nvalue\nEOF"
    result = provider.merge3(base_source: base, ours_source: base, theirs_source: exact)

    expect(result).to include(ok: true, output: exact, diagnostics: [])
  end

  it "conflicts when both sides add different functions at one place" do
    result = provider.merge3(
      base_source: base,
      ours_source: "#{base}ours() { :; }\n",
      theirs_source: "#{base}theirs() { :; }\n"
    )

    expect(result).to include(ok: false, output: nil)
    expect(result.fetch(:diagnostics)).to contain_exactly(hash_including(code: "merge.add_add"))
    expect(result.fetch(:conflicted_output)).to eq(<<~BASH)
      #{base}<<<<<<< ours
      ours() { :; }
      ||||||| base
      =======
      theirs() { :; }
      >>>>>>> theirs
    BASH
  end

  it "merges malformed input as text with a parse warning" do
    malformed = "broken() {\n"
    result = provider.merge3(base_source: base, ours_source: malformed, theirs_source: base)

    expect(result).to include(ok: true, output: malformed)
    expect(result.fetch(:diagnostics)).to contain_exactly(
      hash_including(category: :parse_error, code: "parse.rejected_merged_as_text", blocking: false)
    )
  end

  it "localizes divergent edits to one function and leaves stable source outside markers" do
    ours = base.sub("echo base", "echo ours")
    theirs = base.sub("echo base", "echo theirs")
    result = provider.merge3(base_source: base, ours_source: ours, theirs_source: theirs)

    expect(result).to include(ok: false)
    expect(result.fetch(:diagnostics)).to contain_exactly(hash_including(code: "merge.edit_edit"))
    expect(result.fetch(:conflicted_output)).to start_with("#!/usr/bin/env bash\nshared() {\n<<<<<<<")
  end

  it "conflicts when one side replaces the file and the other adds a function" do
    ["same() { :; }\nsame() { :; }\n", "cat <<EOF\nvalue\nEOF\n"].each do |replacement|
      result = provider.merge3(
        base_source: base,
        ours_source: replacement,
        theirs_source: "#{base}theirs() { :; }\n"
      )

      expect(result).to include(ok: false, output: nil)
      expect(result.fetch(:conflicted_output)).to include(replacement, "theirs() { :; }\n")
    end
  end

  it "merges a command or shebang edit beside an independent addition" do
    command_base = "printf '%s' base\nstable() { :; }\n"
    [[command_base, ["base", "ours"]], [base, ["env bash", "bash"]]].each do |source, edit|
      ours = source.sub(*edit)
      result = provider.merge3(
        base_source: source,
        ours_source: ours,
        theirs_source: "#{source}theirs() { :; }\n"
      )

      expect(result).to include(ok: true, output: "#{ours}theirs() { :; }\n")
    end
  end

  it "merges command changes beside an independent function edit" do
    tail = "stable() { echo base; }\n"
    {
      "printf '%s' base\n" => "printf '%s' base\nprintf '%s' added\n",
      "if ready; then echo old; fi\n" => "if ready; then echo ours; fi\n",
      "first one\nsecond two\n" => "second two\nfirst one\n"
    }.each do |before, after|
      result = provider.merge3(
        base_source: before + tail,
        ours_source: after + tail,
        theirs_source: before + tail.sub("echo base", "echo theirs")
      )

      expect(result).to include(ok: true, output: after + tail.sub("echo base", "echo theirs"))
    end
  end

  it "conflicts when both sides add different tests at one place" do
    test_base = "test_expect_success 'base test' 'echo base'\ntest_done\n"
    ours = test_base.sub("test_done\n", "test_expect_success 'ours test' 'echo ours'\ntest_done\n")
    theirs = test_base.sub("test_done\n", "test_expect_success 'theirs test' 'echo theirs'\ntest_done\n")
    result = provider.merge3(base_source: test_base, ours_source: ours, theirs_source: theirs)

    expect(result).to include(ok: false, output: nil)
    expect(result.fetch(:diagnostics)).to contain_exactly(hash_including(code: "merge.add_add"))
    expect(result.fetch(:conflicted_output)).to end_with(">>>>>>> theirs\ntest_done\n")
  end

  it "merges added and deleted tests beside an independent test edit" do
    first = "test_expect_success 'first test' 'echo first'\n"
    second = "test_expect_success 'second test' 'echo second'\n"
    done = "test_done\n"
    [
      [second, "test_expect_success 'second test' 'echo duplicate'\n"],
      [second, "test_expect_success \"dynamic $title\" 'echo dynamic'\n"],
      [second, "test_expect_success 'redirected test' 'echo redirected' >result\n"],
      ["test_expect_success 'inserted test' 'echo inserted'\n", second],
      []
    ].each do |tests|
      result = provider.merge3(
        base_source: first + second + done,
        ours_source: first + tests.join + done,
        theirs_source: first.sub("echo first", "echo theirs") + second + done
      )

      expect(result).to include(ok: true, output: first.sub("echo first", "echo theirs") + tests.join + done)
    end
  end

  it "conflicts when one side moves a test and the other edits it" do
    first = "test_expect_success 'first test' 'echo first'\n"
    second = "test_expect_success 'second test' 'echo second'\n"
    result = provider.merge3(
      base_source: first + second,
      ours_source: second + first,
      theirs_source: first.sub("echo first", "echo theirs") + second
    )

    expect(result).to include(ok: false, output: nil)
    expect(result.fetch(:diagnostics)).to contain_exactly(hash_including(code: "merge.delete_edit"))
  end

  it "localizes divergent edits to the same literal-title test owner" do
    test_base = "test_expect_success 'same test' 'echo base'\n"
    result = provider.merge3(
      base_source: test_base,
      ours_source: test_base.sub("echo base", "echo ours"),
      theirs_source: test_base.sub("echo base", "echo theirs")
    )

    expect(result.fetch(:diagnostics)).to contain_exactly(hash_including(code: "merge.edit_edit"))
  end

  it "allows identical unstable owners beside independent stable-owner edits" do
    commands = "printf '%s' repeated\nprintf '%s' repeated\n"
    functions = "alpha() { echo base; }\nbeta() { echo base; }\n"
    result = provider.merge3(
      base_source: commands + functions,
      ours_source: commands + functions.sub("alpha() { echo base;", "alpha() { echo ours;"),
      theirs_source: commands + functions.sub("beta() { echo base;", "beta() { echo theirs;")
    )

    expect(result).to include(ok: true)
    expect(result.fetch(:output)).to eq(
      commands + functions.sub("alpha() { echo base;", "alpha() { echo ours;")
                          .sub("beta() { echo base;", "beta() { echo theirs;")
    )
  end

  it "continues to merge independent assignment edits" do
    assignments = "LEFT=base\nRIGHT=base\n"
    result = provider.merge3(
      base_source: assignments,
      ours_source: assignments.sub("LEFT=base", "LEFT=ours"),
      theirs_source: assignments.sub("RIGHT=base", "RIGHT=theirs")
    )

    expect(result).to include(ok: true, output: "LEFT=ours\nRIGHT=theirs\n")
  end

  it "preserves the SmartMerger API" do
    merged = Bash::Merge::SmartMerger.new("added() { :; }\n", base, add_template_only_nodes: true).merge
    expect(merged).to include("shared()", "added()")
  end

  it "keeps declaration range checks byte aligned when multi-byte UTF-8 precedes a declaration" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    utf8_base = "# é\nalpha() { echo 1; }\nbeta() { echo 1; }\n"
    merged = provider.merge3(
      base_source: utf8_base,
      ours_source: utf8_base.sub("echo 1", "echo 2"),
      theirs_source: utf8_base.sub("beta() { echo 1; }", "beta() { echo 3; }")
    )
    expect(merged).to include(ok: true, output: "# é\nalpha() { echo 2; }\nbeta() { echo 3; }\n")

    conflicted = provider.merge3(
      base_source: utf8_base,
      ours_source: utf8_base.sub("alpha() { echo 1; }", "alpha() { echo 2; }"),
      theirs_source: utf8_base.sub("alpha() { echo 1; }", "alpha() { echo 3; }")
    )
    expect(conflicted).to include(ok: false)
    expect(conflicted.fetch(:diagnostics).first).to include(category: :merge_conflict, blocking: true)
  end
end

RSpec.describe "Bash provider conformance" do
  subject(:provider) { Bash::Merge.merge_provider }

  let(:stable) { "stable() { :; }\n" }
  let(:provider_conformance) do
    {
      dialect: :bash,
      backend: :"kreuzberg-language-pack",
      profile_id: :source_preserving,
      role: :workflow,
      requests: {
        analyze: {source: stable},
        diff2: {before_source: stable, after_source: stable.sub(":;", "echo changed;")},
        merge2: {current_source: stable, incoming_source: "#{stable}added() { :; }\n"},
        merge3: {
          base_source: stable,
          ours_source: "#{stable}ours() { :; }\n",
          theirs_source: stable.sub(":;", "echo theirs;")
        }
      },
      parse_failures: false,
      base_adversarial_merge3: {
        request: {
          base_source: "obsolete() { :; }\n#{stable}",
          ours_source: "obsolete() { :; }\n#{stable}",
          theirs_source: stable
        },
        expected_value: [[:function, "stable"]]
      },
      parse_output: lambda { |source|
        provider.analyze(source: source).dig(:analysis, :declarations).map { |item| item.fetch(:signature) }
      }
    }
  end

  it_behaves_like "Ast::Merge::ProviderConformance"
end
# rubocop:enable Metrics/BlockLength
