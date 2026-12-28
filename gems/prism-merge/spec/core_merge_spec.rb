# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Prism::Merge.merge_ruby" do
  let(:template) { "require \"set\"\n\nclass A\n  private\n\n  def a = 1\nend\n" }
  let(:destination) { "class A\n  def b = 2\nend\n" }

  before { skip "Compiled core is unavailable" unless Prism::Merge::TypedCoreProvider.available? }

  it "merges through the core walk" do
    allow(Prism::Merge::SmartMerger).to receive(:new)

    expect(Prism::Merge.merge_ruby(template, destination, "ruby", freeze_token: "kettle-jem")).to include(
      ok: true, output: "require \"set\"\n\nclass A\n  def b = 2\n  private\n\n  def a = 1\nend\n"
    )
    expect(Prism::Merge::SmartMerger).not_to have_received(:new)
  end

  it "keeps the section merger for what the walk cannot express" do
    allow(Prism::Merge::SmartMerger).to receive(:new).and_call_original
    frozen = "# kettle-jem:freeze\nA = 1\n# kettle-jem:unfreeze\n"
    [
      [template, destination, {signature_generator: Prism::Merge.ruby_dsl_signature_generator}],
      [template, destination, {merge_template_requires: false}],
      [template, destination, {template_only_placement: :destination_tail}],
      [template, destination, {remove_template_missing_nodes: true}],
      [template, frozen, {freeze_token: "kettle-jem"}]
    ].each do |incoming, current, options|
      Prism::Merge.merge_ruby(incoming, current, "ruby", **options)
      expect(Prism::Merge::SmartMerger).to have_received(:new).with(incoming, current, any_args).at_least(:once)
    end
  end
end
