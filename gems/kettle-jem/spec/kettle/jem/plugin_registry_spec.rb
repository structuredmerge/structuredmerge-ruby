# frozen_string_literal: true

RSpec.describe Kettle::Jem::PluginRegistry do
  subject(:registry) { described_class.new }

  def run_after_remaining_files
    registry.run(timing: :after, phase: "remaining_files", context: :ctx, actor: :actor, phase_stats: {})
  end

  describe "#run" do
    it "passes only the keywords a callback declares" do
      seen = nil
      registry.register(plugin_name: "narrow", phase: "remaining_files", timing: :after) { |context:| seen = context }

      expect { run_after_remaining_files }.not_to raise_error
      expect(seen).to eq(:ctx)
    end

    it "passes every keyword to a callback that accepts **" do
      seen = nil
      registry.register(plugin_name: "wide", phase: "remaining_files", timing: :after) { |**kwargs| seen = kwargs }

      run_after_remaining_files

      expect(seen).to eq(context: :ctx, actor: :actor, phase: :remaining_files, phase_stats: {}, plugin_name: "wide")
    end
  end
end
