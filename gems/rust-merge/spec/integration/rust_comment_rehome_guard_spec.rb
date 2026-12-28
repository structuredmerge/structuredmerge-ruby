# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Rust comment rehome with an owner deletion and independent edit" do
  it "rehomes the removed owner comment and preserves its separator with both parsers" do
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

    fixture = JSON.parse(File.read(File.expand_path(
      "../../../../../fixtures/polyglot/typed-core/rust_merge3_comment_rehome_on_owner_deletion_with_independent_edit.json",
      __dir__
    )))
    input = fixture.fetch("input")
    request = {
      base_source: input.fetch("base"),
      ours_source: input.fetch("ours"),
      theirs_source: input.fetch("theirs")
    }

    StructuredmergeCore.register_rust_syn_parser("rust.syn.ruby.comment-rehome-guard")
    %i[rust_tslp rust_syn].each do |backend|
      result = Rust::Merge::RustHostProvider.new.merge3(
        family: :rust,
        dialect: :rust,
        backend: backend,
        profile_id: :source_preserving,
        **request
      )
      expect(result.fetch(:ok)).to be(true), "#{backend}: #{result.inspect}"
      expect(result.fetch(:output)).to eq("// Retiring owner.\n\n\n/// Following owner.\nfn following() { 2 }\n"), backend.to_s
      expect(result.fetch(:conflicts)).to be_empty
    end
  end
end
