# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Rust trailing-comment ownership on owner deletion" do
  it "keeps a deleted owner line comment with it and merges the independent edit" do
    expect_fixture_output("rust_merge3_delete_owner_trailing_comment_with_independent_edit")
  end

  it "keeps a deleted owner block comment with it and merges the independent edit" do
    expect_fixture_output("rust_merge3_delete_owner_trailing_block_comment_with_independent_edit")
  end

  it "keeps the complete multiline block comment with its deleted owner" do
    expect_fixture_output("rust_merge3_delete_owner_multiline_trailing_block_comment_with_independent_edit")
  end

  def expect_fixture_output(fixture_id)
    skip "compiled native syn registration is unavailable" unless
      StructuredmergeCore.respond_to?(:register_rust_syn_parser)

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

    StructuredmergeCore.register_rust_syn_parser("rust.syn.#{fixture_id}")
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
