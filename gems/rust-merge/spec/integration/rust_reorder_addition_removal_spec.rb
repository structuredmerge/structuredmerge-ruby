# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Rust reorder, addition, and removal merge" do
  it "merges by the shared contract with both parsers" do
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

    fixture_path = File.expand_path(
      "../../../../../fixtures/polyglot/typed-core/rust_merge3_reorder_with_interior_addition_and_removal.json",
      __dir__
    )
    fixture = JSON.parse(File.read(fixture_path))
    input = fixture.fetch("input")
    request = {
      base_source: input.fetch("base"),
      ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs")
    }

    StructuredmergeCore.register_rust_syn_parser("rust.syn.ruby.reorder-addition-removal")
    %i[rust_syn rust_tslp].each do |backend|
      result = Rust::Merge::RustHostProvider.new.merge3(
        family: :rust,
        dialect: :rust,
        backend: backend,
        profile_id: :source_preserving,
        **request
      )
      expect(result.fetch(:ok)).to be(true), "#{backend}: #{result.inspect}"
      expect(result.fetch(:output)).to eq(fixture.dig("expected", "output")), backend.to_s
    end
  end

  it "merges two removals with both parsers" do
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

    fixture_path = File.expand_path(
      "../../../../../fixtures/polyglot/typed-core/rust_merge3_reorder_with_interior_addition_and_two_removals.json",
      __dir__
    )
    fixture = JSON.parse(File.read(fixture_path))
    input = fixture.fetch("input")
    request = {
      base_source: input.fetch("base"),
      ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs")
    }

    StructuredmergeCore.register_rust_syn_parser("rust.syn.ruby.reorder-addition-two-removals")
    %i[rust_syn rust_tslp].each do |backend|
      result = Rust::Merge::RustHostProvider.new.merge3(
        family: :rust,
        dialect: :rust,
        backend: backend,
        profile_id: :source_preserving,
        **request
      )
      expect(result.fetch(:ok)).to be(true), "#{backend}: #{result.inspect}"
      expect(result.fetch(:output)).to eq(fixture.dig("expected", "output")), backend.to_s
    end
  end

  it "keeps root docs with both parsers" do
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

    fixture_path = File.expand_path(
      "../../../../../fixtures/polyglot/typed-core/rust_merge3_root_doc_edit_reorder_with_removal.json",
      __dir__
    )
    fixture = JSON.parse(File.read(fixture_path))
    input = fixture.fetch("input")
    request = {
      base_source: input.fetch("base"),
      ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs")
    }

    StructuredmergeCore.register_rust_syn_parser("rust.syn.ruby.root-doc-reorder-removal")
    %i[rust_syn rust_tslp].each do |backend|
      result = Rust::Merge::RustHostProvider.new.merge3(
        family: :rust,
        dialect: :rust,
        backend: backend,
        profile_id: :source_preserving,
        **request
      )
      expect(result.fetch(:ok)).to be(true), "#{backend}: #{result.inspect}"
      expect(result.fetch(:output)).to eq(fixture.dig("expected", "output")), backend.to_s
    end
  end

  it "preserves CRLF bytes and Unicode identifiers with both parsers" do
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

    fixture_path = File.expand_path(
      "../../../../../fixtures/polyglot/typed-core/rust_merge3_crlf_unicode_comments_no_final_newline.json",
      __dir__
    )
    fixture = JSON.parse(File.read(fixture_path))
    input = fixture.fetch("input")
    request = {
      base_source: input.fetch("base"),
      ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs")
    }

    StructuredmergeCore.register_rust_syn_parser("rust.syn.ruby.crlf-unicode")
    %i[rust_syn rust_tslp].each do |backend|
      result = Rust::Merge::RustHostProvider.new.merge3(
        family: :rust,
        dialect: :rust,
        backend: backend,
        profile_id: :source_preserving,
        **request
      )
      expect(result.fetch(:ok)).to be(true), "#{backend}: #{result.inspect}"
      expect(result.fetch(:output)).to eq(fixture.dig("expected", "output")), backend.to_s
    end
  end
end
