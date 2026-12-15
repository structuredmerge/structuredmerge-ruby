# frozen_string_literal: true

require "stringio"

RSpec.describe Kettle::Jem do
  describe ".warn_plugin_load_errors" do
    it "warns once per configured plugin that failed to load" do
      registry = Kettle::Jem::PluginRegistry.new(configured_plugins: %w[kettle-drift])
      registry.load_errors << {plugin_name: "kettle-drift", message: "cannot load such file -- kettle/drift"}
      io = StringIO.new

      described_class.warn_plugin_load_errors(registry, io: io)

      expect(io.string).to include(
        "[kettle-jem] WARNING: plugin kettle-drift is configured but could not be loaded",
        "cannot load such file -- kettle/drift",
        "K_JEM_TEMPLATING=true"
      )
      expect(io.string.lines.size).to eq(1)
    end

    it "is silent when every plugin loaded" do
      io = StringIO.new

      described_class.warn_plugin_load_errors(Kettle::Jem::PluginRegistry.new, io: io)

      expect(io.string).to be_empty
    end
  end
end
