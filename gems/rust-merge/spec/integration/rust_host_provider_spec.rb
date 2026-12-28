# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe Rust::Merge::RustHostProvider do
  subject(:provider) { described_class.new }

  before(:context) do
    if File.basename(ENV.fetch("BUNDLE_GEMFILE", "")) == "typed_core.gemfile" && !Rust::Merge::RustHostProvider.available?
      raise "The typed-core artifact test bundle must load structuredmerge-core"
    end
  end

  before {
    skip "compiled typed core is unavailable" unless described_class.available?
    Rust::Merge.register_rust_host_provider!(replace: true)
  }

  let(:request_base) do
    {
      family: :rust,
      dialect: :rust,
      backend: :rust_tslp,
      profile_id: :source_preserving
    }
  end
  let(:base_source) { "fn left() -> i32 { 1 }\n\nfn right() -> i32 { 1 }\n" }
  let(:ours_source) { "fn left() -> i32 { 2 }\n\nfn right() -> i32 { 1 }\n" }
  let(:theirs_source) { "fn left() -> i32 { 1 }\n\nfn right() -> i32 { 2 }\n" }

  it "satisfies the provider contract for every operation through the typed core" do
    expect(described_class.ancestors).not_to include(Ast::Merge::RustHostProvider)
    requests = {
      analyze: request_base.merge(source: base_source),
      diff2: request_base.merge(before_source: base_source, after_source: ours_source),
      merge2: request_base.merge(incoming_source: ours_source, current_source: base_source),
      merge3: request_base.merge(base_source: base_source, ours_source: ours_source, theirs_source: theirs_source)
    }

    requests.each do |operation, request|
      result = provider.public_send(operation, request)
      expect(Ast::Merge::ProviderContract.validate_result!(operation, result)).to eq(result)
      expect(result.fetch(:provider)).to include(provider_id: "rust.rust", backend: :rust_tslp)
      expect(result.fetch(:verification)).to include(rust_core: true)
      expect(result.fetch(:ok)).to be(true), result.inspect
    end
  end

  it "dispatches an explicitly selected Rust provider through the registry" do
    result = Ast::Merge.dispatch_provider(
      :merge2,
      request_base.merge(
        provider_id: "rust.rust",
        incoming_source: ours_source,
        current_source: base_source
      )
    )

    expect(result.fetch(:provider)).to include(provider_id: "rust.rust")
    expect(result.fetch(:verification)).to include(rust_core: true)
    expect(result.fetch(:ok)).to be(true), result.inspect
  end

  it "merges independent function edits" do
    request = request_base.merge(
      base_source: base_source,
      ours_source: ours_source,
      theirs_source: theirs_source
    )

    rust = provider.merge3(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq(base_source.gsub("{ 1 }", "{ 2 }"))
  end

  it "merges independent named item edits" do
    base = "const LIMIT: usize = 1;\n\nstruct Config {\n    value: usize,\n}\n"
    ours = base.sub("LIMIT: usize = 1", "LIMIT: usize = 2")
    theirs = base.sub("value: usize", "value: u64")
    request = request_base.merge(base_source: base, ours_source: ours, theirs_source: theirs)

    rust = provider.merge3(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq(ours.sub("value: usize", "value: u64"))
  end

  it "keeps the current side in merge2" do
    request = request_base.merge(incoming_source: ours_source, current_source: base_source)
    rust = provider.merge2(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq(base_source)
    expect(rust.fetch(:verification)).to include(directional_roles_preserved: true, output_reparsed: true)
  end

  it "reports edits when declaration identity is unchanged" do
    result = provider.diff2(request_base.merge(before_source: base_source, after_source: ours_source))

    expect(result.fetch(:ok)).to be(true), result.inspect
    change = result.fetch(:changes).find { |entry| entry[:path] == "/function:left" }
    expect(change).to include(
      before: hash_including(present: true, source_role: :before, line_range: [1, 1]),
      after: hash_including(present: true, source_role: :after, line_range: [1, 1]),
      change: :edited
    )
  end

  it "preserves named declaration kinds in typed analysis and diff paths" do
    source = "const LIMIT: usize = 1;\n\nstruct Config {\n    value: usize,\n}\n"
    analysis = provider.analyze(request_base.merge(source: source))
    paths = analysis.dig(:analysis, :declarations).map { |declaration| declaration.fetch(:path) }

    expect(paths).to contain_exactly("/const:LIMIT", "/struct:Config")

    changed = source.sub("LIMIT: usize = 1", "LIMIT: usize = 2")
    diff = provider.diff2(request_base.merge(before_source: source, after_source: changed))

    expect(diff.fetch(:changes).map { |change| change.fetch(:path) }).to include("/const:LIMIT")
  end

  it "reports added and deleted declarations with explicit presence records" do
    after_source = "fn left() -> i32 { 1 }\n\nfn added() -> i32 { 4 }\n"
    result = provider.diff2(request_base.merge(before_source: base_source, after_source: after_source))

    expect(result.fetch(:ok)).to be(true), result.inspect
    deleted = result.fetch(:changes).find { |entry| entry[:path] == "/function:right" }
    added = result.fetch(:changes).find { |entry| entry[:path] == "/function:added" }
    expect(deleted).to include(
      before: hash_including(present: true, source_role: :before, line_range: [3, 3]),
      after: {present: false, source_role: :after, line_range: [nil, nil]},
      change: :deleted
    )
    expect(added).to include(
      before: {present: false, source_role: :before, line_range: [nil, nil]},
      after: hash_including(present: true, source_role: :after, line_range: [3, 3]),
      change: :added
    )
  end

  it "fails closed on malformed source with a normalized parse diagnostic" do
    request = request_base.merge(source: "fn {")
    result = provider.analyze(request)

    expect(result.fetch(:ok)).to be(false)
    expect(result.fetch(:provider)).to include(provider_id: "rust.rust")
    expect(result.fetch(:diagnostics).first).to include(category: :parse_error, blocking: true)
  end

  it "preserves a localized conflict envelope for incompatible edits" do
    conflicting_theirs = base_source.sub("fn left() -> i32 { 1 }", "fn left() -> i32 { 3 }")
    result = provider.merge3(
      request_base.merge(base_source: base_source, ours_source: ours_source, theirs_source: conflicting_theirs)
    )

    expect(result.fetch(:ok)).to be(false)
    expect(result.fetch(:provider)).to include(provider_id: "rust.rust")
    expect(result.fetch(:conflicts)).not_to be_empty
  end

  it "merges independent edits when both sides reorder declarations" do
    reordered_ours = base_source.sub(
      "fn left() -> i32 { 1 }\n\nfn right() -> i32 { 1 }",
      "fn right() -> i32 { 1 }\n\nfn left() -> i32 { 2 }"
    )
    reordered_theirs = base_source.sub(
      "fn left() -> i32 { 1 }\n\nfn right() -> i32 { 1 }",
      "fn right() -> i32 { 3 }\n\nfn left() -> i32 { 1 }"
    )
    request = request_base.merge(
      base_source: base_source,
      ours_source: reordered_ours,
      theirs_source: reordered_theirs
    )
    rust = provider.merge3(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq("fn right() -> i32 { 3 }\n\nfn left() -> i32 { 2 }\n")
  end

  it "preserves comment and layout ownership for independent edits" do
    base = "// left documentation\nfn left() -> i32 { 1 }\n\n// right documentation\nfn right() -> i32 { 1 }\n"
    ours = base.sub("fn left() -> i32 { 1 }", "fn left() -> i32 { 2 }")
    theirs = base.sub("fn right() -> i32 { 1 }", "fn right() -> i32 { 2 }")
    request = request_base.merge(base_source: base, ours_source: ours, theirs_source: theirs)

    rust = provider.merge3(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq(base.gsub("{ 1 }", "{ 2 }"))
  end

  it "selects changed leading comments with their owner revision" do
    base = "// left documentation\nfn left() -> i32 { 1 }\n\n// right documentation\nfn right() -> i32 { 1 }\n"
    ours = base.sub("// left documentation", "// left documentation updated")
    theirs = base.sub("fn right() -> i32 { 1 }", "fn right() -> i32 { 2 }")
    request = request_base.merge(base_source: base, ours_source: ours, theirs_source: theirs)

    rust = provider.merge3(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to eq(
      "// left documentation updated\nfn left() -> i32 { 1 }\n\n// right documentation\nfn right() -> i32 { 2 }\n"
    )
  end

  it "attaches a comment after a use item to the following declaration" do
    base = "use std::fmt;\n// constant documentation\nconst LIMIT: usize = 1;\nfn right() -> usize { 1 }\n"
    ours = base.sub("// constant documentation", "// updated constant documentation")
    theirs = base.sub("fn right() -> usize { 1 }", "fn right() -> usize { 2 }")
    request = request_base.merge(base_source: base, ours_source: ours, theirs_source: theirs)

    rust = provider.merge3(request)

    expect(rust.fetch(:ok)).to be(true), rust.inspect
    expect(rust.fetch(:output)).to include("// updated constant documentation")
  end

  it "merges a removal or an addition beside an independent edit" do
    deletion = request_base.merge(
      base_source: base_source,
      ours_source: ours_source,
      theirs_source: "fn left() -> i32 { 1 }\n"
    )
    addition = request_base.merge(
      base_source: "fn left() -> i32 { 1 }\n",
      ours_source: "fn left() -> i32 { 2 }\n",
      theirs_source: "fn left() -> i32 { 1 }\n\nfn right() -> i32 { 3 }\n"
    )

    expect(provider.merge3(deletion)).to include(ok: true, output: "fn left() -> i32 { 2 }\n")
    expect(provider.merge3(addition)).to include(
      ok: true, output: "fn left() -> i32 { 2 }\n\nfn right() -> i32 { 3 }\n"
    )
  end

  it "projects native identities and UTF-8 byte spans without loading the prototype" do
    source = "// é\nfn f() {}\n"
    result = provider.analyze(source: source)
    expect(result).to include(ok: true)
    expect(result.dig(:analysis, :declarations)).to contain_exactly(
      hash_including(path: "/function:f", line_range: [2, 2], byte_range: {"start_byte" => 6, "end_byte" => 15})
    )
    expect(result.dig(:analysis, :facts, "owners", 0, "node_ids")).not_to be_empty
    expect(Gem.loaded_specs.keys).not_to include("structuredmerge_host_prototype")
  end

  it "projects outer documentation and attributes onto the declaration owner range" do
    path = File.expand_path("../../../../../fixtures/polyglot/ast-merge/native_owner_prefix_ownership.json", __dir__)
    fixture = JSON.parse(File.read(path))

    fixture.fetch("cases").each do |case_data|
      source = case_data.fetch("source")
      native = Rust::Merge::Provider.new.analyze(source: source)
      rust = provider.analyze(source: source)

      expect(native.fetch(:ok)).to be(true), native.inspect
      expect(rust.fetch(:ok)).to be(true), rust.inspect
      native_owner = native.dig(:analysis, :declarations).find do |item|
        item[:signature] == [:function, "stable"]
      end
      rust_owner = rust.dig(:analysis, :declarations).find { |item| item[:path] == case_data.fetch("owner_path") }
      expect(native_owner).to include(line_range: case_data.fetch("owner_line_range"))
      expect(rust_owner).to include(
        line_range: case_data.fetch("owner_line_range"),
        byte_range: {
          "start_byte" => case_data.fetch("owner_byte_range").first,
          "end_byte" => case_data.fetch("owner_byte_range").last
        }
      )
    end
  end

  it "retains module docs and imports while inserting outer docs and new declarations" do
    result = provider.merge2(incoming_source: "//! incoming module\nuse std::fmt;\n/// é added\nfn f() {}\n",
      current_source: "//! current module\nuse std::fmt;\n// footer\n")
    expect(result).to include(ok: true,
      output: "//! current module\nuse std::fmt;\n/// é added\nfn f() {}\n// footer\n")
    expect(result.fetch(:verification)).to include(output_reparsed: true, directional_roles_preserved: true)
    expect(provider.merge2(incoming_source: "use std::io;\nfn f() {}\n",
      current_source: "use std::fmt;\n")).to include(ok: true,
        output: "use std::io;\nfn f() {}\nuse std::fmt;\n")
    expect(provider.merge2(incoming_source: "struct T;\n",
      current_source: "")).to include(ok: true, output: "struct T;\n")
  end

  it "takes ours when only ours edits an owner and adds another" do
    ours = ours_source + "fn added() {}\n"
    result = provider.merge3(base_source: base_source, ours_source: ours, theirs_source: base_source)
    expect(result).to include(ok: true, output: ours, conflicts: [])
    expect(JSON.generate(result)).not_to include("#<StructuredmergeCore::")
  end

  it "reports layout diffs and deterministically reparses unchanged source" do
    source = "use std::fmt;\nfn f() {}"
    diff = provider.diff2(before_source: source, after_source: source.sub("\nfn f", "\n\nfn f"))
    expect(diff).to include(ok: true)
    expect(diff.fetch(:changes)).to contain_exactly(hash_including(subject_ref: "document", change: :edited))
    request = {base_source: source, ours_source: source, theirs_source: source}
    result = provider.merge3(request)
    expect(result).to include(ok: true, output: source)
    expect(result.fetch(:verification)).to include(output_reparsed: true)
    expect(JSON.generate(result)).to eq(JSON.generate(provider.merge3(request)))
  end

  it "reports use declaration changes with the same owner dispositions as the native provider" do
    source = "use std::fmt;\n// \u00e9\nfn f() {}"
    changed = source.sub("std::fmt", "std::io")
    native = Rust::Merge::Provider.new.diff2(before_source: source, after_source: changed)
    rust = provider.diff2(before_source: source, after_source: changed)

    expect(native.fetch(:ok)).to be(true), native.inspect
    expect(rust.fetch(:ok)).to be(true), rust.inspect
    native_dispositions = native.fetch(:changes).map do |change|
      [change.fetch(:change), change.dig(:before, :present), change.dig(:after, :present)]
    end
    rust_owner_changes = rust.fetch(:changes).reject { |change| change[:subject_ref] == "document" }
    rust_dispositions = rust_owner_changes.map do |change|
      [change.fetch(:change), change.dig(:before, :present), change.dig(:after, :present)]
    end
    expect(rust_dispositions).to match_array(native_dispositions)
    expect(rust_owner_changes).to contain_exactly(
      hash_including(path: "/use:std::fmt", change: :deleted),
      hash_including(path: "/use:std::io", change: :added)
    )
    expect(rust.fetch(:changes)).to include(hash_including(subject_ref: "document", change: :edited))
  end

  it "honours the marker width and side labels" do
    result = provider.merge3(base_source: "fn f() -> i32 { 1 }\n", ours_source: "fn f() -> i32 { 2 }\n", theirs_source: "fn f() -> i32 { 3 }\n",
      conflict_marker_size: 9, labels: {base: "old", ours: "mine", theirs: "yours"})

    expect(result).to include(ok: false, output: nil)
    expect(result.fetch(:conflicted_output).lines.grep(/\A[<|=>]/).map(&:chomp)).to eq(
      ["<<<<<<<<< mine", "||||||||| old", "=========", ">>>>>>>>> yours"]
    )
  end

  it "rejects unsupported selectors, syntax and framing without changing caller bytes" do
    expect(provider.analyze(source: base_source, dialect: :go)).to include(ok: false)
    expect(provider.analyze(source: base_source, comments: true)).to include(ok: false)
    expect(provider.analyze(source: "macro_rules! m { () => {} }\n")).to include(ok: false)
    request = {base_source: base_source, ours_source: base_source, theirs_source: base_source}
    expect(provider.merge3(request.merge(path_name: "file.rs", labels: {},
      conflict_marker_size: "7"))).to include(ok: true)
    expect(provider.analyze(source: "\xFF".b)).to include(ok: false)
    bytes = base_source.b
    expect(provider.analyze(source: bytes)).to include(ok: true)
    expect(bytes.encoding).to eq(Encoding::ASCII_8BIT)
  end

  it "merges malformed input as text with a parse warning" do
    fixture_path = File.expand_path("../../../../../fixtures/polyglot/typed-core/rust_merge3_malformed_owner.json",
      __dir__)
    fixture = JSON.parse(File.read(fixture_path))
    input = fixture.fetch("input")
    request = request_base.merge(base_source: input.fetch("base"), ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs"))
    result = provider.merge3(request)
    fixture.fetch("assertions").each do |assertion|
      expect(result.fetch(assertion.fetch("field").to_sym)).to eq(assertion.fetch("value"))
    end
    expect(result.fetch(:diagnostics)).to contain_exactly(
      hash_including(category: :parse_error, code: "parse.rejected_merged_as_text")
    )
  end
end
