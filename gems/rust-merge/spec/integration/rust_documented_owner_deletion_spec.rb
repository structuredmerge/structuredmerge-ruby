# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Rust documentation ownership on item deletion" do
  it "keeps all documentation with the deleted item owner" do
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

    fixture_ids = %w[
      rust_merge3_delete_documented_owner_with_independent_edit
      rust_merge3_delete_module_inner_doc_owner_with_independent_edit
    ]
    StructuredmergeCore.register_rust_syn_parser("rust.syn.ruby.documented-owner-deletion")

    fixture_ids.each do |fixture_id|
      fixture = JSON.parse(File.read(File.expand_path(
        "../../../../../fixtures/polyglot/typed-core/#{fixture_id}.json",
        __dir__
      )))
      input = fixture.fetch("input")
      request = {
        base_source: input.fetch("base"),
        ours_source: input.fetch("ours"),
        theirs_source: input.fetch("theirs")
      }

      %i[rust_tslp rust_syn].each do |backend|
        result = Rust::Merge::RustHostProvider.new.merge3(
          family: :rust,
          dialect: :rust,
          backend: backend,
          profile_id: :source_preserving,
          **request
        )
        expect(result.fetch(:ok)).to be(true), "#{backend}: #{result.inspect}"
        expect(result.fetch(:output)).to eq(fixture.dig("expected", "output")), backend.to_s
        expect(result.fetch(:conflicts)).to be_empty
      end
    end
  end
end
