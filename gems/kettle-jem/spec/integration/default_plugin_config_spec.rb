# frozen_string_literal: true

RSpec.describe Kettle::Jem, "default plugin pre-flight" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  def config_path(root)
    File.join(root, ".structuredmerge", "kettle-jem.yml")
  end

  it "adds kettle-sponsors to a destination plugins list before templating runs" do
    Dir.mktmpdir("kettle-jem-default-plugins") do |root|
      write_tree(root, ".structuredmerge/kettle-jem.yml" => "plugins:\n  - kettle-drift\n")

      added = described_class.send(:ensure_default_plugin_config!, root)

      expect(added).to eq(["kettle-sponsors"])
      expect(YAML.safe_load_file(config_path(root)).fetch("plugins")).to eq(%w[kettle-drift kettle-sponsors])
      expect(described_class.send(:ensure_default_plugin_config!, root)).to eq([])
    end
  end

  it "creates the plugins list when the destination config has none" do
    Dir.mktmpdir("kettle-jem-default-plugins-none") do |root|
      write_tree(root, ".structuredmerge/kettle-jem.yml" => "defaults:\n  preference: template\n")

      described_class.send(:ensure_default_plugin_config!, root)

      expect(YAML.safe_load_file(config_path(root)).fetch("plugins")).to eq(%w[kettle-sponsors])
    end
  end

  it "leaves mapping-style plugin toggles and projects without a config alone" do
    Dir.mktmpdir("kettle-jem-default-plugins-skip") do |root|
      expect(described_class.send(:ensure_default_plugin_config!, root)).to eq([])

      write_tree(root, ".structuredmerge/kettle-jem.yml" => "plugins:\n  kettle-drift: true\n  kettle-sponsors: false\n")
      expect(described_class.send(:ensure_default_plugin_config!, root)).to eq([])
    end
  end
end
