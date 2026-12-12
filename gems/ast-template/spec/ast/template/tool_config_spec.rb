# frozen_string_literal: true

require "tmpdir"

RSpec.describe Ast::Template::ToolConfig do
  let(:options) { {canonical: ".structuredmerge/demo.yml", legacy: [".demo.yml"], tool: "demo"} }

  around do |example|
    Dir.mktmpdir do |dir|
      @root = dir
      example.run
    end
  end

  def write(rel, content)
    path = File.join(@root, rel)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  describe ".path" do
    it "returns the canonical path when no file exists" do
      expect(described_class.path(@root, **options)).to eq(File.join(@root, ".structuredmerge/demo.yml"))
    end

    it "prefers the canonical file" do
      write(".structuredmerge/demo.yml", "a: 1\n")

      expect(described_class.path(@root, **options)).to eq(File.join(@root, ".structuredmerge/demo.yml"))
    end

    it "falls back to the first existing legacy file" do
      write(".demo.yml", "a: 1\n")

      expect(described_class.path(@root, **options)).to eq(File.join(@root, ".demo.yml"))
    end

    it "accepts a single legacy path as a String" do
      write(".demo.yml", "a: 1\n")

      expect(described_class.path(@root, **options, legacy: ".demo.yml")).to eq(File.join(@root, ".demo.yml"))
    end

    it "rejects a canonical file together with a legacy file" do
      write(".structuredmerge/demo.yml", "a: 1\n")
      write(".demo.yml", "a: 2\n")

      expect { described_class.path(@root, **options) }.to raise_error(
        described_class::Error,
        "Invalid demo config: both .structuredmerge/demo.yml and legacy .demo.yml exist in #{@root}. " \
          "The legacy file is silently ignored when both are present, so this combination is not supported. " \
          "Merge any unique settings from .demo.yml into .structuredmerge/demo.yml, then delete .demo.yml."
      )
    end

    it "raises the caller's error class" do
      custom = Class.new(StandardError)
      write(".structuredmerge/demo.yml", "a: 1\n")
      write(".demo.yml", "a: 2\n")

      expect { described_class.path(@root, **options, error_class: custom) }.to raise_error(custom)
    end
  end

  describe ".relative_path" do
    it "returns the resolved path relative to the project root" do
      write(".demo.yml", "a: 1\n")

      expect(described_class.relative_path(@root, **options)).to eq(".demo.yml")
    end
  end

  describe ".load" do
    it "returns an empty Hash when no config exists" do
      expect(described_class.load(@root, **options)).to eq({})
    end

    it "returns an empty Hash for an empty file" do
      write(".structuredmerge/demo.yml", "")

      expect(described_class.load(@root, **options)).to eq({})
    end

    it "parses the config, permitting Date by default" do
      write(".structuredmerge/demo.yml", "name: demo\nsince: 2026-12-12\n")

      expect(described_class.load(@root, **options)).to eq("name" => "demo", "since" => Date.new(2026, 12, 12))
    end

    it "reports YAML syntax errors with the relative path" do
      write(".structuredmerge/demo.yml", "a: [\n")

      expect { described_class.load(@root, **options) }.to raise_error(
        described_class::Error, /\AInvalid \.structuredmerge\/demo\.yml: /
      )
    end

    it "rejects a non-mapping root" do
      write(".structuredmerge/demo.yml", "- a\n- b\n")

      expect { described_class.load(@root, **options) }.to raise_error(
        described_class::Error, "Invalid demo config: root must be a mapping"
      )
    end

    it "yields the parsed config for tool-specific validation" do
      write(".structuredmerge/demo.yml", "templates: nope\n")

      expect {
        described_class.load(@root, **options) do |config|
          raise described_class::Error, "templates must be a mapping" unless config["templates"].is_a?(Hash)
        end
      }.to raise_error(described_class::Error, "templates must be a mapping")
    end

    it "raises the caller's error class for invalid YAML" do
      custom = Class.new(StandardError)
      write(".structuredmerge/demo.yml", "a: [\n")

      expect { described_class.load(@root, **options, error_class: custom) }.to raise_error(custom)
    end
  end
end
