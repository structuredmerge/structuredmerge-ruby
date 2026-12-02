# frozen_string_literal: true

RSpec.describe Kettle::Jem::PluginContext do
  it "supports Hash-style reads for plugins written against a Hash context" do
    context = described_class.new(project_root: "/tmp/x", mode: "apply", facts: {}, recipe_pack: {}, recipe_reports: [], changed_files: [], diagnostics: [])

    expect(context[:project_root]).to eq("/tmp/x")
    expect(context["mode"]).to eq("apply")
    expect(context[:helpers]).to be_nil
  end
end
